import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app_device.dart';
import 'core_bridge.dart';
import 'diary_service.dart';
import 'local_files.dart';
import 'local_store.dart';
import 'picture_in_picture.dart';
import 'portable_data.dart';
import 'ui/app.dart';
import 'ui/theme/app_theme.dart';
import 'cover_shape.dart';
import 'window_frame.dart';
import 'window_on_top.dart';
import 'windows_data_migration.dart';

/// 预加载启动图并等它真正解码完成。
///
/// 这段时间系统 LaunchScreen 正显示的是**同一张图**，所以「等待」在用户眼里
/// 就是「启动图停在那里」，不会多出一段黑屏。等图进了内存再 runApp，
/// Flutter 首帧就能立刻铺上同一张图，从系统启动图过渡过来完全无感。
Future<void> _precacheLaunchImage() async {
  const image = AssetImage('assets/launch.png');
  final completer = Completer<void>();
  image.resolve(ImageConfiguration.empty).addListener(
    ImageStreamListener(
      (_, _) {
        if (!completer.isCompleted) completer.complete();
      },
      onError: (_, _) {
        if (!completer.isCompleted) completer.complete();
      },
    ),
  );
  await completer.future;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(CoverShapes.load());
  await _precacheLaunchImage();
  if (Platform.isAndroid) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(AppTheme.systemBars(Brightness.dark));
  }
  if (Platform.isWindows) {
    enablePortableData();
    if (portableDataPath == null) await migrateWindowsData();
    await windowManager.ensureInitialized();
    await rememberWindowFrame();
  }
  if (Platform.isMacOS) {
    await windowManager.ensureInitialized();
    try {
      await windowManager.waitUntilReadyToShow(
        const WindowOptions(
          size: Size(1280, 800),
          minimumSize: desktopMinimumSize,
          center: true,
        ),
        () async {
          await rememberWindowFrame();
          await windowManager.show();
        },
      );
    } catch (_) {}
  }
  if (Platform.isWindows || Platform.isMacOS) await restoreWindowOnTop();
  MediaKit.ensureInitialized();
  // 尽早 runApp：系统启动图消失到 Flutter 首帧之间不能有空档。
  // 以前这里 `await AppDevice.detect()`（要过一次 method channel）排在 runApp
  // 之前，启动图收掉后先黑一瞬才出画面，看起来就是「闪一下」。
  // 设备信息本来就会在 _initialize 里由 _refreshDevice() 再检测一次，
  // 这里直接用默认值起界面，静态启动页立刻铺上，观感和微信/抖音一致。
  runApp(const AppBootstrap());
  DiaryService.add('[App] 应用启动，平台: ${Platform.operatingSystem}');
}

class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key, this.device = const AppDevice()});
  final AppDevice device;
  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap>
    with WidgetsBindingObserver {
  final repository = NativeRepository();
  LocalStore? store;
  Object? error;
  late AppDevice device = widget.device;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    DiaryService.add('[App] 生命周期：${state.name}');
    if (state == AppLifecycleState.resumed && Platform.isAndroid) {
      unawaited(_refreshDevice());
    }
  }

  Future<void> _refreshDevice() async {
    final detected = await AppDevice.detect(fallback: device);
    if (!mounted ||
        (device.television == detected.television &&
            device.version == detected.version)) {
      return;
    }
    setState(() => device = detected);
  }

  Future<void> _initialize() async {
    setState(() => error = null);
    try {
      final preferences = await SharedPreferences.getInstance();
      await _refreshDevice();
      await repository.initialize();
      final support = await getApplicationSupportDirectory();
      final local = await LocalStore.open(
        preferences,
        LocalFiles(Directory(path.join(support.path, 'store'))),
      );
      if (!mounted) return;
      setState(() {
        store = local;
        repository.access = local;
      });
    } catch (failure) {
      if (mounted) setState(() => error = failure);
    }
  }

  @override
  Widget build(BuildContext context) => DuanjuApp(
    repository: repository,
    store: store,
    bootstrapError: error?.toString(),
    onRetry: _initialize,
    television: device.television,
    version: device.version,
  );
}
