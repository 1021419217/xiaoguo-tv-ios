import 'package:flutter/material.dart';
import '../../local_store.dart';
import '../app_scope.dart';
import '../widgets/group_card.dart';
import 'accent_color_picker.dart';
import 'settings_rows.dart';
const themeModes = {'light': '浅色', 'dark': '深色', 'system': '跟随系统'};
// 界面模式（改设备形态）：用户可手动切换 手机/平板/电视/窗口 形态。
const displayModes = {
  'auto': '自动识别设备',
  'television': '电视',
  'phone': '手机',
  'pad': '平板',
  'window': '窗口',
};
Map<String, String> get availableDisplayModes => {
  for (final MapEntry(:key, :value) in displayModes.entries)
    if (desktopPlatform || key != 'window') key: value,
};
String platformDisplayMode(String mode) =>
    mode == 'window' && !desktopPlatform ? 'pad' : mode;
class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: '主题与色彩', compact: true),
        GroupCard(
          children: [
            SettingsTile(
              title: '主题模式',
              subtitle: themeModes[store.themeMode] ?? themeModes['system']!,
              // 主题切换统一走整行 → 三态弹窗（浅色/深色/跟随系统）；
              // 原先右侧的日/夜拨动开关抢不到点击（整行 InkWell 优先）且与
              // 弹窗入口重复，按刘总要求去掉，与「重点色」行一样用侧三角。
              onTap: () async {
                final selection = await showOptionDialog(
                  context,
                  title: '主题模式',
                  options: themeModes,
                  selected: store.themeMode,
                );
                if (selection != null && context.mounted) {
                  await saveSetting(
                    context,
                    () => store.setThemeMode(selection),
                  );
                }
              },
            ),
            const Divider(indent: 16, endIndent: 16),
            SettingsTile(
              title: '重点色',
              subtitle: accentColorLabel(store),
              onTap: () => showAccentColorSheet(context, store),
            ),
            const Divider(indent: 16, endIndent: 16),
            SwitchTile(
              title: '海报氛围背景',
              subtitle: '柔和跟随首页海报，关闭后使用默认背景色',
              value: store.ambientBackdrop,
              onChanged: (value) =>
                  saveSetting(context, () => store.setAmbientBackdrop(value)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const SectionHeader(title: '交互与开关', compact: true),
        GroupCard(
          children: [
            SwitchTile(
              title: '纯黑深色模式',
              subtitle: '深色时背景改为纯黑，适合 OLED 屏幕',
              value: store.pureBlack,
              onChanged: (value) =>
                  saveSetting(context, () => store.setPureBlack(value)),
            ),
            const Divider(indent: 16, endIndent: 16),
            SwitchTile(
              title: '全局震动',
              subtitle: '关闭后切页、点按等触觉反馈不再震动；播放器手势由播放器里的开关单独控制',
              value: store.hapticsEnabled,
              onChanged: (value) =>
                  saveSetting(context, () => store.setHapticsEnabled(value)),
            ),
            const Divider(indent: 16, endIndent: 16),
            SwitchTile(
              title: '长按封面追剧',
              subtitle: '长按视频封面快速加入或取消追剧；关闭后仍可点详情页的追剧按钮',
              value: store.longPressFollow,
              onChanged: (value) =>
                  saveSetting(context, () => store.setLongPressFollow(value)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const SectionHeader(title: '封面显示', compact: true),
        GroupCard(
          children: [
            if (!AppScope.of(context).television) ...[
              SwitchTile(
                title: '首页大海报',
                subtitle: '关闭后发现页不显示顶部轮播大海报，只保留片单网格',
                value: store.showHero,
                onChanged: (value) =>
                    saveSetting(context, () => store.setShowHero(value)),
              ),
              const Divider(indent: 16, endIndent: 16),
              SwitchTile(
                title: '在主页显示模糊封面按钮',
                subtitle: '发现页站源按钮左边显示眼睛按钮，点一下模糊封面，再点恢复',
                value: store.blurCoversButton,
                onChanged: (value) => saveSetting(
                  context,
                  () => store.setBlurCoversButton(value),
                ),
              ),
              const Divider(indent: 16, endIndent: 16),
              SwitchTile(
                title: '模糊所有界面的封面',
                subtitle: store.blurCoversButton
                    ? '关闭后只模糊发现页的封面'
                    : '需先打开在主页显示模糊封面按钮',
                value: store.blurCoversButton && store.blurAllCovers,
                onChanged: store.blurCoversButton
                    ? (value) => saveSetting(
                        context,
                        () => store.setBlurAllCovers(value),
                      )
                    : null,
              ),
              const Divider(indent: 16, endIndent: 16),
              SettingsTile(
                title: '开屏自动模糊封面',
                subtitle: store.blurCoversButton
                    ? coverBlurLaunchModes[store.blurCoversLaunch]!
                    : '需先打开在主页显示模糊封面按钮',
                enabled: store.blurCoversButton,
                onTap: store.blurCoversButton
                    ? () async {
                        final selection = await showOptionDialog(
                          context,
                          title: '开屏自动模糊封面',
                          options: coverBlurLaunchModes,
                          selected: store.blurCoversLaunch,
                        );
                        if (selection != null && context.mounted) {
                          await saveSetting(
                            context,
                            () => store.setBlurCoversLaunch(selection),
                          );
                        }
                      }
                    : null,
              ),
            ],
            if (AppScope.of(context).television)
              SwitchTile(
                title: '搜索用字母键盘',
                subtitle: '开启后按确认键弹出字母键盘，可按拼音首字母搜；关闭时使用系统输入法',
                value: store.televisionKeyboard,
                onChanged: (value) => saveSetting(
                  context,
                  () => store.setTelevisionKeyboard(value),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        const SectionHeader(title: '设备形态', compact: true),
        GroupCard(
          children: [
            SettingsTile(
              title: '界面模式',
              subtitle: displayModes[platformDisplayMode(store.displayMode)]!,
              onTap: () async {
                final selection = await showOptionDialog(
                  context,
                  title: '界面模式',
                  options: availableDisplayModes,
                  selected: platformDisplayMode(store.displayMode),
                );
                if (selection != null && context.mounted) {
                  await saveSetting(
                    context,
                    () => store.setDisplayMode(selection),
                  );
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}
