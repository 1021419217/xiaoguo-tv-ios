import 'dart:math';

import 'package:path/path.dart' as path;

import 'app_device.dart';
import 'core_bridge.dart';
import 'download_collections.dart';
import 'safe_file_name.dart';
import 'models.dart';

String exportFileName(String title, int number, int episodes) {
  final width = max(2, '${max(number, episodes)}'.length);
  return '${safeFileName(title)} 第${'$number'.padLeft(width, '0')}集.mp4';
}

/// 取某一集已处理好的本地 mp4 路径，供「保存到相册 / 用其他应用打开」复用。
/// 未下载、仍是加密分片、或还没转成 mp4 时抛中文提示。
Future<String> localExportPath(
  AppRepository repository,
  Drama drama,
  Episode episode,
) async {
  final plan = await repository.localPlayback(drama, episode);
  if (plan == null ||
      !plan.local ||
      plan.decryptionKey.isNotEmpty ||
      path.extension(plan.url).toLowerCase() != '.mp4') {
    throw AppFailure('这一集还没有处理成 mp4，暂时不能保存或分享');
  }
  return plan.url;
}

Future<void> exportDownload(
  AppRepository repository,
  DownloadJob job, {
  required bool delete,
}) async {
  final plan = await repository.localPlayback(job.drama, job.episode);
  if (plan == null ||
      !plan.local ||
      plan.decryptionKey.isNotEmpty ||
      path.extension(plan.url).toLowerCase() != '.mp4') {
    throw AppFailure('第 ${job.episode.number} 集还没有处理成 mp4，暂时不能导出');
  }
  await AppDevice.exportVideo(
    plan.url,
    safeFileName(job.drama.title),
    exportFileName(job.drama.title, job.episode.number, job.drama.episodes),
  );
  if (!delete) return;
  final result = await controlDownloadJobs(repository, 'remove', [job.id]);
  if (result.failures.isNotEmpty) {
    throw AppFailure('已导出，但 App 内副本未能删除：${result.failures.values.first}');
  }
}
