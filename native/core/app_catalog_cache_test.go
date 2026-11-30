package core

import (
	"encoding/json"
	"testing"
)

// 列表卡片不带集数时模块显式返回 0，缓存合并必须尊重这个 0，
// 否则旧缓存的假集数（如共 1 集）会被塞回来，和详情页真实集数不一致。
func TestMergeNativeDramaKeepsExplicitZeroEpisodes(t *testing.T) {
	previous := LibraryDrama{ID: "x:1", Episodes: 1}
	fresh := LibraryDrama{ID: "x:1", Episodes: 0, EpisodesExplicit: true}
	got := MergeNativeDrama(previous, fresh)
	if got.Episodes != 0 {
		t.Fatalf("explicit zero overwritten: Episodes = %d, want 0", got.Episodes)
	}
}

// 模块根本没给集数字段时才用旧缓存兜底，保持原有行为不变。
func TestMergeNativeDramaFillsMissingEpisodes(t *testing.T) {
	previous := LibraryDrama{ID: "x:2", Episodes: 8}
	fresh := LibraryDrama{ID: "x:2", Episodes: 0}
	got := MergeNativeDrama(previous, fresh)
	if got.Episodes != 8 {
		t.Fatalf("missing episodes not filled: Episodes = %d, want 8", got.Episodes)
	}
}

// 归一化要能区分「显式给 0」和「字段缺失」，否则两条合并路径无法区分。
func TestNativeNormalizeMarksExplicitEpisodes(t *testing.T) {
	var explicit Drama
	if err := json.Unmarshal([]byte(`{"id":"e:1","title":"t","totalEpisode":0}`), &explicit); err != nil {
		t.Fatal(err)
	}
	out := NativeNormalize(explicit)
	if !out.EpisodesExplicit {
		t.Fatal("explicit totalEpisode: 0 should set EpisodesExplicit")
	}

	var missing Drama
	if err := json.Unmarshal([]byte(`{"id":"e:2","title":"t"}`), &missing); err != nil {
		t.Fatal(err)
	}
	out2 := NativeNormalize(missing)
	if out2.EpisodesExplicit {
		t.Fatal("missing episode fields should not set EpisodesExplicit")
	}
}
