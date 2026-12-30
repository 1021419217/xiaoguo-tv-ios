import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'motion.dart';

/// 抄自上游 Xanerix/guoapp 的圆角与超椭圆形状定义，供上游播放器面板复用。
abstract final class AppRadius {
  static const double card = 24;
  static const double item = 14;
  static const double control = 12;
  static const double tag = 6;
}

RoundedSuperellipseBorder smoothShape(
  double radius, {
  BorderSide side = BorderSide.none,
}) => RoundedSuperellipseBorder(
  borderRadius: BorderRadius.circular(radius),
  side: side,
);

/// 全剧TV「Lumenic 玻璃拟态」视觉 + 小果 2.0 的 pureBlack / pageTransitions。
///
/// 合并原则：保留小果 2.0 的全部公开签名（AppTheme.build 的 pureBlack 参数、
/// motion.dart 的页面转场），把全剧TV 的纯黑玻璃拟态配色、卡片、胶囊按钮、
/// 字重与半透明导航条整体叠加进来。pureBlack 打开时用 AMOLED 纯黑覆盖底色，
/// 其余分层容器仍沿用玻璃拟态的冷调深灰，二者不冲突。
abstract final class AppTheme {
  static ThemeMode mode(String preference) => switch (preference) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static SystemUiOverlayStyle systemBars(Brightness brightness) {
    final icons = brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: icons,
      statusBarBrightness: brightness,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static ThemeData build(
    Color seed,
    Brightness brightness, {
    required bool television,
    bool pureBlack = false,
    Color? accent,
  }) {
    final base = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final dark = brightness == Brightness.dark;
    final chipSelected = accent ??
        (dark ? const Color(0xFFF2F2F5) : const Color(0xFF1C1C1E));
    final chipSelectedInk = accent == null
        ? (dark ? const Color(0xFF111114) : Colors.white)
        : (accent.computeLuminance() > 0.62 ? Colors.black : Colors.white);

    // 照抄 dsh-Go `DshSurfaces.dark(AppAccent.graphite)`：
    // 石墨中性色由 OKLCH 保持明度、转色相 262°、彩度 ×0.25 推导，
    // 页面渐变与光晕由 DshBackdrop 绘制，卡片走 GlassCard 白 5% + 发丝 7%（零模糊）。
    final glassScheme = dark
        ? base.copyWith(
            surface: const Color(0xFF1E1F21),
            onSurface: const Color(0xFFE8E9EB),
            onSurfaceVariant: const Color(0xFFB9BBBD),
            outline: const Color(0xFF737578),
            outlineVariant: const Color(0xFF303135),
            surfaceContainerLowest: const Color(0xFF18191B),
            surfaceContainerLow: const Color(0xFF222326),
            surfaceContainer: const Color(0xFF252628),
            surfaceContainerHigh: const Color(0xFF2A2B2E),
            surfaceContainerHighest: const Color(0xFF2E3033),
            surfaceDim: const Color(0xFF18191B),
            surfaceBright: const Color(0xFF323337),
            // 默认素白（不染色，保持中性黑玻璃）；用户选了重点色（预设或自定义）
            // 时，primary 一组由该色驱动：开关/进度条/选中态/主按钮都跟着变。
            primary: accent ?? const Color(0xFFF2F2F5),
            onPrimary: accent == null
                ? const Color(0xFF111114)
                : (accent.computeLuminance() > 0.62
                      ? Colors.black
                      : Colors.white),
            primaryFixedDim: accent ?? const Color(0xFFFFFFFF),
            primaryContainer: accent == null
                ? Colors.white.withValues(alpha: 0.18)
                : accent.withValues(alpha: 0.24),
            onPrimaryContainer: accent == null ? Colors.white : accent,
            secondaryContainer: Colors.white.withValues(alpha: 0.06),
            onSecondaryContainer: const Color(0xFFE8E9EB),
            tertiaryContainer: Colors.white.withValues(alpha: 0.06),
            onTertiaryContainer: Colors.white,
          )
        : base.copyWith(
            surface: Colors.white,
            surfaceContainerLowest: const Color(0xFFF7F5F8),
            surfaceContainerLow: const Color(0xFFF1EFF4),
            surfaceContainer: const Color(0xFFECEAEF),
            surfaceContainerHigh: const Color(0xFFE6E4EA),
            surfaceContainerHighest: const Color(0xFFE0DEE5),
            // 浅色下默认走中性深灰；选了重点色时同样由该色驱动。
            primary: accent ?? const Color(0xFF1C1C1E),
            onPrimary: accent == null
                ? Colors.white
                : (accent.computeLuminance() > 0.62
                      ? Colors.black
                      : Colors.white),
            primaryFixedDim: accent ?? const Color(0xFF1C1C1E),
            primaryContainer: accent == null
                ? Colors.black.withValues(alpha: 0.10)
                : accent.withValues(alpha: 0.18),
            onPrimaryContainer: accent == null
                ? const Color(0xFF1C1C1E)
                : accent,
            secondaryContainer: Colors.black.withValues(alpha: 0.08),
            onSecondaryContainer: const Color(0xFF1C1C1E),
            tertiaryContainer: Colors.black.withValues(alpha: 0.08),
            onTertiaryContainer: const Color(0xFF1C1C1E),
          );

    // pureBlack 只把「底」压到纯黑，容器层级继续保留玻璃拟态的冷调深灰，
    // 这样胶囊、卡片、对话框依旧有分层，不会糊成一片。
    final scheme = pureBlack && dark
        ? glassScheme.copyWith(
            surface: Colors.black,
            surfaceDim: Colors.black,
            surfaceContainerLowest: Colors.black,
            surfaceContainerLow: const Color(0xFF0B0B0B),
            surfaceContainer: const Color(0xFF121212),
            surfaceContainerHigh: const Color(0xFF1A1A1A),
            surfaceContainerHighest: const Color(0xFF242424),
          )
        : glassScheme;

    const radius = 18.0;
    final background = dark
        ? (pureBlack ? Colors.black : const Color(0xFF1F2022))
        : scheme.surfaceContainerLowest;
    // 卡片用半透明磨砂：低不透明度 + 细描边，让下层内容与模糊透出来。
    final glass = CardThemeData(
      color: dark
          ? Colors.white.withValues(alpha: 0.05)
          : scheme.surfaceContainer,
      elevation: 0,
      margin: EdgeInsets.zero,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: smoothShape(
        radius,
        side: BorderSide(
          color: dark
              ? Colors.white.withValues(alpha: 0.07)
              : scheme.outlineVariant,
          width: 0.5,
        ),
      ),
    );

    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      highlightColor: dark
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.black.withValues(alpha: 0.06),
      splashColor: dark
          ? Colors.white.withValues(alpha: 0.10)
          : Colors.black.withValues(alpha: 0.10),
      hoverColor: dark
          ? Colors.white.withValues(alpha: 0.05)
          : Colors.black.withValues(alpha: 0.05),
      // 角标（底栏下载数）之前走 M3 默认的 error 色，深色主题下是紫色，
      // 和纯黑玻璃拟态割裂。统一用中性高光：深色=白底深字，浅色=深底白字。
      badgeTheme: BadgeThemeData(
        backgroundColor: scheme.primary,
        textColor: scheme.onPrimary,
        smallSize: 16,
        largeSize: 18,
        textStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
      // 小果 2.0 的页面转场（电视端禁用动画）保持不变。
      pageTransitionsTheme: pageTransitions(television: television),
      // 手机/平板/电视：全局关闭 Tooltip 长按气泡（触屏没有 hover，长按弹字
      // 纯属误触，且散落在十几个组件里逐个删不干净）。桌面端保留默认 hover 提示。
      tooltipTheme: switch (defaultTargetPlatform) {
        TargetPlatform.windows ||
        TargetPlatform.macOS ||
        TargetPlatform.linux => null,
        _ => const TooltipThemeData(triggerMode: TooltipTriggerMode.manual),
      },
      cardTheme: glass,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: systemBars(brightness),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      // 分段标签栏（下载页等）：默认黑白反色；选了重点色时走重点色。
      tabBarTheme: TabBarThemeData(
        labelColor: accent ?? (dark ? Colors.white : scheme.primary),
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: accent ?? (dark ? Colors.white : scheme.primary),
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: smoothShape(
          24,
          side: BorderSide(color: scheme.outlineVariant, width: 0.5),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: dark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.05),
        selectedColor: chipSelected,
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: dark
              ? const Color(0xFFE8E9EB)
              : const Color(0xFF1C1C1E),
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: chipSelectedInk,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        side: BorderSide(
          color: dark
              ? Colors.white.withValues(alpha: 0.10)
              : scheme.outlineVariant,
        ),
        showCheckmark: false,
        elevation: 0,
        shadowColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: accent ?? scheme.primary),
        ),
      ),
      // 主按钮一律「白底黑字胶囊」，选中态同样靠反色，而不是主题色高亮。
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: dark ? const Color(0xFFF2F2F5) : scheme.primary,
          foregroundColor: dark ? const Color(0xFF111114) : scheme.onPrimary,
          disabledBackgroundColor: Colors.white.withValues(alpha: 0.16),
          disabledForegroundColor: Colors.white.withValues(alpha: 0.45),
          shape: const StadiumBorder(),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ),
      // 开关：默认走黑白反色（开启白轨+深色圆点，关闭极淡白轨+灰点）；
      // 用户选了重点色时，开启轨道换成重点色、圆点按对比度取黑/白。
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          if (selected) {
            if (accent != null) {
              return accent.computeLuminance() > 0.62
                  ? Colors.black
                  : Colors.white;
            }
            return dark ? const Color(0xFF111114) : Colors.white;
          }
          return dark
              ? Colors.white.withValues(alpha: 0.55)
              : scheme.onSurfaceVariant;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          if (selected) {
            if (accent != null) return accent;
            return dark ? const Color(0xFFF2F2F5) : scheme.primary;
          }
          return dark
              ? Colors.white.withValues(alpha: 0.10)
              : scheme.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          if (selected) return Colors.transparent;
          return dark ? Colors.white.withValues(alpha: 0.14) : scheme.outline;
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent ?? (dark ? Colors.white : scheme.primary),
        linearTrackColor: dark
            ? Colors.white.withValues(alpha: 0.22)
            : Colors.black.withValues(alpha: 0.10),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        minVerticalPadding: 8,
      ),
      // 全局提示条：与首页「切换分类」的玻璃胶囊同一套语言——
      // 深色半透底 + 极细白描边 + 大圆角，悬浮在底栏之上。
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark
            ? Colors.black.withValues(alpha: 0.72)
            : const Color(0xFFF7F5F8).withValues(alpha: 0.94),
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        contentTextStyle: TextStyle(
          color: dark ? Colors.white : const Color(0xFF1C1C1E),
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
        actionTextColor: dark
            ? const Color(0xFF8EC5FF)
            : (accent ?? const Color(0xFF1C1C1E)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.22)
                : Colors.black.withValues(alpha: 0.10),
          ),
        ),
        dismissDirection: DismissDirection.down,
      ),
    );

    final titled = theme.copyWith(
      textTheme: theme.textTheme.copyWith(
        headlineMedium: theme.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        headlineSmall: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        titleLarge: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
        ),
        titleMedium: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: theme.appBarTheme.copyWith(
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: scheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark
            ? const Color(0x990A0A0C)
            : Colors.white.withValues(alpha: 0.80),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.white.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return theme.textTheme.labelMedium?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
      ),
    );
    return television ? _television(titled) : titled;
  }

  /// 播放器界面固定使用的中性墨色，不随「重点色」变化。
  static Color playerInk(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xFFF2F2F5)
      : const Color(0xFF1C1C1E);

  /// 播放器界面的选中填充，与素白主题的 primaryContainer 相同。
  static Color playerFill(Brightness brightness) =>
      brightness == Brightness.dark
      ? Colors.white.withValues(alpha: 0.18)
      : Colors.black.withValues(alpha: 0.10);

  /// 播放器界面专用：不跟随用户选择的「重点色」。
  /// 只把 primary 组以及被重点色驱动的开关 / 进度条 / 分段标签栏还原成素白，
  /// 其余配色与 [base] 完全一致。
  static ThemeData neutralPlayer(ThemeData base) {
    final dark = base.brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFF2F2F5) : const Color(0xFF1C1C1E);
    final scheme = base.colorScheme;
    final selectedThumb = dark ? const Color(0xFF111114) : Colors.white;
    WidgetStateProperty<Color?> selectedTrack(
      WidgetStateProperty<Color?>? fallback,
    ) => WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) return ink;
      return fallback?.resolve(states);
    });
    return base.copyWith(
      colorScheme: scheme.copyWith(
        primary: ink,
        onPrimary: dark ? const Color(0xFF111114) : Colors.white,
        primaryFixedDim: dark ? const Color(0xFFFFFFFF) : ink,
        primaryContainer: dark
            ? Colors.white.withValues(alpha: 0.18)
            : Colors.black.withValues(alpha: 0.10),
        onPrimaryContainer: dark ? Colors.white : ink,
      ),
      tabBarTheme: base.tabBarTheme.copyWith(
        labelColor: ink,
        indicatorColor: ink,
      ),
      progressIndicatorTheme: base.progressIndicatorTheme.copyWith(color: ink),
      switchTheme: base.switchTheme.copyWith(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return selectedThumb;
          return base.switchTheme.thumbColor?.resolve(states);
        }),
        trackColor: selectedTrack(base.switchTheme.trackColor),
      ),
    );
  }

  static ThemeData _television(ThemeData theme) {
    final colors = theme.colorScheme;
    final button = ButtonStyle(
      overlayColor: WidgetStateProperty.resolveWith<Color?>(
        (states) => states.contains(WidgetState.focused)
            ? colors.onSurface.withValues(alpha: 0.12)
            : null,
      ),
      minimumSize: const WidgetStatePropertyAll(Size(52, 48)),
    );
    return theme.copyWith(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      focusColor: colors.primary.withValues(alpha: 0.16),
      iconButtonTheme: IconButtonThemeData(style: button),
      filledButtonTheme: FilledButtonThemeData(style: button),
      outlinedButtonTheme: OutlinedButtonThemeData(style: button),
      textButtonTheme: TextButtonThemeData(style: button),
    );
  }
}
