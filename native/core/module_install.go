package core

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"strings"
)

const (
	modulePackageBytes  = 8 << 20
	moduleManifestBytes = 64 << 10
	modulePackageFolder = "module-packages"
)

var modulePackageToken = regexp.MustCompile(`^[0-9a-f]{32}$`)

type nativeModuleInfo struct {
	ID           string   `json:"id"`
	Name         string   `json:"name"`
	Version      string   `json:"version"`
	Description  string   `json:"description"`
	Hosts        []string `json:"hosts"`
	Capabilities []string `json:"capabilities"`
	Adult        bool     `json:"adult"`
	Installed    bool     `json:"installed"`
	Previous     string   `json:"previous,omitempty"`
	Token        string   `json:"token,omitempty"`
	Error        string   `json:"error,omitempty"`
	// Pinned 表示这是用户手动装的版本，启动时不许内置版本回灌覆盖。
	Pinned bool `json:"pinned,omitempty"`
	// FromBuiltin 标记本次 prepare 的来源是内置清单，install 时据此解除锁定。
	FromBuiltin bool `json:"-"`
}

func moduleInfo(manifest ModuleManifest) nativeModuleInfo {
	return nativeModuleInfo{ID: manifest.ID, Name: manifest.Name, Version: manifest.Version, Description: manifest.Description,
		Hosts: manifest.Hosts, Capabilities: manifest.Capabilities, Adult: *manifest.Adult}
}

func (engine *nativeEngine) modules() ([]nativeModuleInfo, error) {
	entries, err := os.ReadDir(engine.downloader.moduleRoot())
	if errors.Is(err, os.ErrNotExist) {
		return []nativeModuleInfo{}, nil
	}
	if err != nil {
		return nil, err
	}
	items := []nativeModuleInfo{}
	for _, entry := range entries {
		if !entry.IsDir() || strings.HasPrefix(entry.Name(), ".") {
			continue
		}
		module, err := readModule(filepath.Join(engine.downloader.moduleRoot(), entry.Name()))
		if err != nil {
			items = append(items, nativeModuleInfo{ID: entry.Name(), Name: entry.Name(), Error: err.Error()})
			continue
		}
		info := moduleInfo(module.manifest)
		info.Pinned = engine.downloader.pinnedModules()[module.manifest.ID]
		if !registeredProviderSource(module.manifest.ID) {
			info.Error = "模块未能加载，详见诊断日志"
		}
		items = append(items, info)
	}
	return items, nil
}

func (engine *nativeEngine) prepareModule(ctx context.Context, file, address, indexed string, bundled bool) (nativeModuleInfo, error) {
	return engine.prepareModuleFrom(ctx, file, address, indexed, bundled, false)
}

// preparePersonalModule 从个人在线仓库取模块，其它流程与官方索引一致。
func (engine *nativeEngine) preparePersonalModule(ctx context.Context, indexed string) (nativeModuleInfo, error) {
	return engine.prepareModuleFrom(ctx, "", "", indexed, false, true)
}

func (engine *nativeEngine) prepareModuleFrom(ctx context.Context, file, address, indexed string, bundled, personal bool) (nativeModuleInfo, error) {
	var raw []byte
	var err error
	switch {
	case personal:
		raw, err = engine.personalIndexedModulePackage(ctx, indexed)
	case indexed != "":
		raw, err = engine.indexedModulePackage(ctx, indexed, bundled)
	case address != "":
		raw, err = engine.downloadModulePackage(ctx, address)
	default:
		raw, err = readModulePackage(file)
	}
	if err != nil {
		return nativeModuleInfo{}, err
	}
	module, err := unpackModule(raw)
	if err != nil {
		return nativeModuleInfo{}, err
	}
	if indexed != "" && module.manifest.ID != indexed {
		return nativeModuleInfo{}, fmt.Errorf("索引里的 %s 实际是模块 %s", indexed, module.manifest.ID)
	}
	if err := moduleConflict(module.manifest); err != nil {
		return nativeModuleInfo{}, err
	}
	folder := filepath.Join(engine.cacheDirectory, modulePackageFolder)
	if err := os.RemoveAll(folder); err != nil {
		return nativeModuleInfo{}, err
	}
	if err := os.MkdirAll(folder, 0o700); err != nil {
		return nativeModuleInfo{}, err
	}
	token := make([]byte, 16)
	_, _ = rand.Read(token)
	info := moduleInfo(module.manifest)
	info.Token = hex.EncodeToString(token)
	info.FromBuiltin = bundled
	if err := os.WriteFile(filepath.Join(folder, info.Token+".zip"), raw, 0o600); err != nil {
		return nativeModuleInfo{}, err
	}
	// 记录本次安装来源。手动/地址来源要锁定，防止下次启动被内置版本回灌覆盖；
	// 但来源信息只在 prepare 阶段知道，install 阶段只有 token，所以落到 sidecar 文件。
	if err := os.WriteFile(filepath.Join(folder, info.Token+".origin"), []byte(installOrigin(info)), 0o600); err != nil {
		return nativeModuleInfo{}, err
	}
	if installed, err := readModule(filepath.Join(engine.downloader.moduleRoot(), module.manifest.ID)); err == nil {
		info.Installed, info.Previous = true, installed.manifest.Version
	}
	info.Pinned = !bundled
	return info, nil
}

func installOrigin(info nativeModuleInfo) string {
	if info.FromBuiltin {
		return "builtin"
	}
	return "manual"
}


func (engine *nativeEngine) installModule(token string) (map[string]any, error) {
	if !modulePackageToken.MatchString(token) {
		return nil, errors.New("安装包已失效，请重新选择")
	}
	staged := filepath.Join(engine.cacheDirectory, modulePackageFolder, token+".zip")
	raw, err := os.ReadFile(staged)
	if err != nil {
		return nil, errors.New("安装包已失效，请重新选择")
	}
	origin, _ := os.ReadFile(filepath.Join(engine.cacheDirectory, modulePackageFolder, token+".origin"))
	fromBuiltin := string(origin) == "builtin"
	manifest, code, err := modulePackageFiles(raw)
	if err != nil {
		return nil, err
	}
	module, err := parseModule(manifest, code)
	if err != nil {
		return nil, err
	}
	d := engine.downloader
	loadedModules.Lock()
	defer loadedModules.Unlock()
	if err := moduleConflict(module.manifest); err != nil {
		return nil, err
	}
	id := module.manifest.ID
	if err := d.writeModuleLocked(id, manifest, code); err != nil {
		return nil, err
	}
	// 从内置分类安装：解除「已移除内置」标记，允许内置版本正常回灌更新。
	// 手动/地址/在线仓库安装：保持锁定——既不动内置移除标记，也记上 pin，
	// 这样下次启动不会被内置的高版本覆盖用户主动选的版本，也不再提示更新。
	if fromBuiltin {
		if err := d.markBundledRemoved(id, false); err != nil {
			return nil, err
		}
		if err := d.markModulePinned(id, false); err != nil {
			return nil, err
		}
	} else {
		if err := d.markModulePinned(id, true); err != nil {
			return nil, err
		}
	}
	_ = os.Remove(staged)
	_ = os.Remove(filepath.Join(engine.cacheDirectory, modulePackageFolder, token+".origin"))
	d.reloadModuleLocked(id)
	if !registeredProviderSource(id) {
		return nil, errors.New("模块已写入但未能加载，详见诊断日志")
	}
	// 模块升级后，旧版本抓的目录缓存必须失效：缓存键是「站源|分类」，不含
	// 模块版本；不清的话新版本装上也继续吐旧排序/旧签名封面的数据，用户会
	// 以为「更新没生效」。只清该模块的缓存，不动其他站源与其他数据。
	engine.invalidateModuleCache(id)
	return map[string]any{"source": id, "sources": engine.sourceList()}, nil
}

// invalidateModuleCache 清掉某模块（含其别名）在内存与磁盘上的目录/分类/推荐缓存。
// 模块刚更新时调用，确保新版本第一次进入分类页一定走网络重新抓取。
func (engine *nativeEngine) invalidateModuleCache(id string) {
	canonical := canonicalProviderSource(id)
	source := id
	if canonical != "" {
		source = canonical
	}
	engine.mu.Lock()
	for key := range engine.catalogs {
		if catalogCacheBelongsTo(key, source, id) {
			delete(engine.catalogs, key)
		}
	}
	for key := range engine.catalogStates {
		if catalogCacheBelongsTo(key, source, id) {
			delete(engine.catalogStates, key)
		}
	}
	delete(engine.categoryOptions, source)
	delete(engine.categoryOptions, id)
	delete(engine.categoryVersions, source)
	delete(engine.categoryVersions, id)
	for key := range engine.recommendations {
		if strings.HasPrefix(key, source+"|recommendation:") || strings.HasPrefix(key, id+"|recommendation:") {
			delete(engine.recommendations, key)
		}
	}
	_ = engine.writeCatalogDiskLocked()
	engine.mu.Unlock()
}

func catalogCacheBelongsTo(key, source, id string) bool {
	if key == source || key == id {
		return true
	}
	return strings.HasPrefix(key, source+"|") || strings.HasPrefix(key, id+"|")
}

func (engine *nativeEngine) uninstallModule(name string) (map[string]any, error) {
	if name == "" || !filepath.IsLocal(name) || filepath.Base(name) != name || strings.HasPrefix(name, ".") {
		return nil, errors.New("模块标识无效")
	}
	d := engine.downloader
	loadedModules.Lock()
	defer loadedModules.Unlock()
	if err := os.RemoveAll(filepath.Join(d.moduleRoot(), name)); err != nil {
		return nil, err
	}
	if err := d.markBundledRemoved(name, true); err != nil {
		return nil, err
	}
	// 卸载即解除用户锁定：这样下次无论从内置还是别处装，都按新来源重新判定。
	if err := d.markModulePinned(name, false); err != nil {
		return nil, err
	}
	// 清掉缓存目录里可能残存的暂存安装包。这是「明明卸载了，装新版本却还是读到旧包」
	// 的常见来源——暂存 zip 按随机 token 命名，跟模块目录分离，之前卸载从不清理，
	// 只有手动清缓存才会消失。
	_ = os.RemoveAll(filepath.Join(engine.cacheDirectory, modulePackageFolder))
	d.reloadModuleLocked(name)
	return map[string]any{"sources": engine.sourceList()}, nil
}

func (d *Downloader) writeModuleLocked(id string, manifest, code []byte) error {
	root := d.moduleRoot()
	temporary := filepath.Join(root, "."+id+".installing")
	if err := os.RemoveAll(temporary); err != nil {
		return err
	}
	if err := os.MkdirAll(temporary, 0o700); err != nil {
		return err
	}
	defer os.RemoveAll(temporary)
	if err := os.WriteFile(filepath.Join(temporary, moduleManifest), manifest, 0o600); err != nil {
		return err
	}
	if err := os.WriteFile(filepath.Join(temporary, moduleEntry), code, 0o600); err != nil {
		return err
	}
	target := filepath.Join(root, id)
	if err := os.RemoveAll(target); err != nil {
		return err
	}
	return os.Rename(temporary, target)
}

func (engine *nativeEngine) downloadModulePackage(ctx context.Context, address string) ([]byte, error) {
	parsed, err := url.Parse(strings.TrimSpace(address))
	if err != nil || (parsed.Scheme != "https" && parsed.Scheme != "http") || parsed.Host == "" {
		return nil, errors.New("请填写以 http:// 或 https:// 开头的安装包地址")
	}
	raw, err := engine.fetchLimited(ctx, parsed.String(), modulePackageBytes)
	if err != nil {
		return nil, fmt.Errorf("下载安装包失败：%w", err)
	}
	return raw, nil
}

func (engine *nativeEngine) fetchLimited(ctx context.Context, address string, limit int) ([]byte, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, address, nil)
	if err != nil {
		return nil, err
	}
	// GitHub 的 contents 接口默认返回 JSON 包装（base64），
	// 声明 raw 才直接拿到文件原文，省掉解码也不会被 CDN 缓存太久。
	if strings.HasPrefix(address, "https://api.github.com/") {
		request.Header.Set("Accept", "application/vnd.github.raw")
		request.Header.Set("User-Agent", "xiaoguo-tv")
	}
	response, err := engine.downloader.client.Do(request)
	if err != nil {
		return nil, err
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("HTTP %d", response.StatusCode)
	}
	raw, err := io.ReadAll(io.LimitReader(response.Body, int64(limit)+1))
	if err != nil {
		return nil, err
	}
	if len(raw) > limit {
		if limit >= 1<<20 {
			return nil, fmt.Errorf("文件超过 %d MB", limit>>20)
		}
		return nil, fmt.Errorf("文件超过 %d KB", limit>>10)
	}
	return raw, nil
}

func readModulePackage(file string) ([]byte, error) {
	handle, err := os.Open(file)
	if err != nil {
		return nil, errors.New("无法读取所选文件")
	}
	defer handle.Close()
	raw, err := io.ReadAll(io.LimitReader(handle, modulePackageBytes+1))
	if err != nil {
		return nil, errors.New("无法读取所选文件")
	}
	if len(raw) > modulePackageBytes {
		return nil, fmt.Errorf("安装包超过 %d MB", modulePackageBytes>>20)
	}
	return raw, nil
}

func unpackModule(raw []byte) (*jsModule, error) {
	manifest, code, err := modulePackageFiles(raw)
	if err != nil {
		return nil, err
	}
	return parseModule(manifest, code)
}

func modulePackageFiles(raw []byte) (manifest, code []byte, err error) {
	archive, err := zip.NewReader(bytes.NewReader(raw), int64(len(raw)))
	if err != nil {
		return nil, nil, errors.New("安装包不是有效的 zip 文件")
	}
	files := map[string]*zip.File{}
	var prefixes []string
	for _, file := range archive.File {
		name := strings.TrimPrefix(strings.ReplaceAll(file.Name, `\`, "/"), "./")
		files[name] = file
		if name == moduleManifest {
			prefixes = append(prefixes, "")
		} else if folder, base := path.Split(name); base == moduleManifest && strings.Count(folder, "/") == 1 {
			prefixes = append(prefixes, folder)
		}
	}
	if len(prefixes) != 1 {
		return nil, nil, fmt.Errorf("安装包根目录或唯一的文件夹里应有 %s 和 %s", moduleManifest, moduleEntry)
	}
	if manifest, err = readPackageFile(files[prefixes[0]+moduleManifest], moduleManifestBytes); err != nil {
		return nil, nil, err
	}
	if code, err = readPackageFile(files[prefixes[0]+moduleEntry], moduleEntryBytes); err != nil {
		return nil, nil, err
	}
	return manifest, code, nil
}

func readPackageFile(file *zip.File, limit int) ([]byte, error) {
	if file == nil {
		return nil, fmt.Errorf("安装包里缺少 %s", moduleEntry)
	}
	if file.UncompressedSize64 > uint64(limit) {
		return nil, fmt.Errorf("%s 超过 %d KB", path.Base(file.Name), limit>>10)
	}
	reader, err := file.Open()
	if err != nil {
		return nil, fmt.Errorf("无法解压 %s", path.Base(file.Name))
	}
	defer reader.Close()
	data, err := io.ReadAll(io.LimitReader(reader, int64(limit)+1))
	if err != nil {
		return nil, fmt.Errorf("无法解压 %s", path.Base(file.Name))
	}
	if len(data) > limit {
		return nil, fmt.Errorf("%s 超过 %d KB", path.Base(file.Name), limit>>10)
	}
	return data, nil
}
