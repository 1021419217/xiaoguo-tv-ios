import 'package:flutter/material.dart';

import '../../core_bridge.dart';
import '../../local_store.dart';
import '../../models.dart';
import '../../source_modules.dart';
import '../app_scope.dart';
import '../widgets/glass_dialog.dart';
import '../widgets/app_snack_bar.dart';

Future<String?> applyModuleInstall(
  AppRepository repository,
  LocalStore store,
  SourceModule module, {
  bool enable = true,
}) async {
  final id = await repository.installModule(module.token);
  // 以前在本机「删除」过的源会留下 sourceDeleted 标记，装上也不会出现，这里一起清掉。
  try {
    await store.restoreDeletedSource(id);
  } catch (_) {
    // 清理失败不该让安装本身报错，站源管理页里还能手动恢复。
  }
  if (enable && !module.installed) {
    await store.setSourceEnabled(id, true);
  }
  final site = SourceSite.byId(id);
  if (site.devices && !await repository.sourceDevices(id)) {
    try {
      if (!await repository.sourceDevices(id, register: true)) {
        throw AppFailure('设备注册未完成');
      }
    } catch (failure) {
      return '${module.name} 已安装，但$failure；下次打开应用时会再次注册';
    }
  }
  if (site.account) {
    try {
      final account = await repository.sourceAccount(id);
      if (account.guest && !account.loggedIn) {
        final result = await repository.ensureGuestSourceAccount(id);
        if (!result.loggedIn) {
          throw AppFailure('游客账号注册未完成');
        }
      }
    } catch (failure) {
      return '${module.name} 已安装，但$failure；稍后可在模块页手动登录';
    }
  }
  return null;
}

Future<String> installIndexedModules(
  AppRepository repository,
  LocalStore store,
  List<ModuleIndexEntry> entries, {
  bool enable = true,
}) async {
  final failures = <String>[];
  final notices = <String>[];
  for (final entry in entries) {
    try {
      final warning = await applyModuleInstall(
        repository,
        store,
        await repository.prepareModule(
          indexed: entry.id,
          bundled: entry.bundled,
        ),
        enable: enable,
      );
      if (warning != null) notices.add(warning);
    } catch (failure) {
      failures.add('${entry.name}：$failure');
    }
  }
  return [
    '已安装 ${entries.length - failures.length} 个站源',
    if (failures.isNotEmpty) '${failures.length} 个失败：${failures.join('；')}',
    ...notices,
  ].join('，');
}

Future<void> offerRestoredModules(
  BuildContext context,
  LocalStore store,
) async {
  final wanted = store.takeRestoredModules();
  if (wanted.isEmpty || !store.profile.admin || store.locked) return;
  final repository = AppScope.of(context).repository;
  final messenger = ScaffoldMessenger.of(context);
  final List<ModuleIndexEntry> entries;
  final List<String> unknown;
  try {
    final installed = {
      for (final module in await repository.modules()) module.id,
    };
    final latest = <String, ModuleIndexEntry>{};
    for (final entry in (await repository.moduleIndex()).entries) {
      final current = latest[entry.id];
      if (current == null ||
          isNewerModuleVersion(entry.version, current.version)) {
        latest[entry.id] = entry;
      }
    }
    final missing = [
      for (final id in wanted)
        if (!installed.contains(id)) id,
    ];
    entries = [for (final id in missing) ?latest[id]];
    unknown = [
      for (final id in missing)
        if (!latest.containsKey(id)) id,
    ];
  } catch (failure) {
    messenger.showSnackBar(
      appSnackBar(context, content: Text('无法读取模块仓库，备份里的模块未安装：$failure')),
    );
    return;
  }
  if (entries.isEmpty || !context.mounted) return;
  final accepted = await showBatchInstallDialog(
    context,
    entries: entries,
    title: '安装备份里的模块？',
    message: [
      '备份里有 ${entries.length} 个模块本机还没有安装，安装后按备份里的站源开关启用。',
      if (unknown.isNotEmpty) '另有 ${unknown.length} 个模块不在仓库里，需要手动安装。',
    ].join(''),
  );
  if (accepted != true) return;
  messenger.showSnackBar(appSnackBar(context, content: Text('正在安装 ${entries.length} 个模块')));
  final summary = await installIndexedModules(
    repository,
    store,
    entries,
    enable: false,
  );
  messenger.showSnackBar(appSnackBar(context, content: Text(summary)));
}

/// 批量安装确认：磨砂玻璃 + 可滚动清单，长列表不会把弹窗顶爆。
Future<bool?> showBatchInstallDialog(
  BuildContext context, {
  required List<ModuleIndexEntry> entries,
  required String title,
  required String message,
}) {
  final colors = Theme.of(context).colorScheme;
  final adult = entries.where((entry) => entry.adult).length;
  return showGlassCard<bool>(
    context: context,
    title: title,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(message),
        const Text('各站源可访问的域名和功能，安装后可在「已安装」里查看。'),
        for (final entry in entries)
          Row(
            spacing: 8,
            children: [
              Expanded(child: Text('${entry.name} · ${entry.version}')),
              if (entry.adult)
                Text('限制级', style: TextStyle(color: colors.error)),
            ],
          ),
        if (adult > 0)
          Text('包含 $adult 个限制级站源。', style: TextStyle(color: colors.error)),
        const Text('安装失败的会跳过，完成后提示结果。'),
      ],
    ),
    actionsBuilder: (dialogContext) => [
      GlassAction(
        label: '取消',
        onPressed: () => Navigator.pop<bool>(dialogContext, false),
      ),
      GlassAction(
        label: '全部安装',
        primary: true,
        onPressed: () => Navigator.pop<bool>(dialogContext, true),
      ),
    ],
  );
}
