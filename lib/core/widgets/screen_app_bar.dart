import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ScreenAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final bool isUrdu;
  final List<Widget>? actions;
  final bool showBackButton;

  const ScreenAppBar({
    super.key,
    required this.title,
    required this.isUrdu,
    this.actions,
    this.showBackButton = true,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final fontFamily = isUrdu ? 'NooriNastaleeq' : null;

    return ThemedAppBar(
      child: AppBar(
        backgroundColor: AppTheme.backgroundColor,
        foregroundColor: AppTheme.darkColor,
        elevation: 0,
        leading: showBackButton
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.maybePop(context),
              )
            : null,
        automaticallyImplyLeading: showBackButton,
        title: UrduAwareText(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            fontFamily: fontFamily,
            color: AppTheme.darkColor,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: actions != null
            ? [
                ...actions!,
                const SizedBox(width: 8),
              ]
            : null,
      ),
    );
  }
}

class AppBarIconButtonTheme extends StatelessWidget {
  final Widget child;

  const AppBarIconButtonTheme({super.key, required this.child});

  static IconButtonThemeData get buttonTheme => forHeader();

  static IconButtonThemeData forHeader({bool onDark = false}) =>
      IconButtonThemeData(
        style: IconButton.styleFrom(
          backgroundColor: onDark
              ? Colors.white.withValues(alpha: 0.12)
              : Color.lerp(AppTheme.backgroundColor, Colors.white, 0.42),
          foregroundColor: onDark ? Colors.white : AppTheme.darkColor,
          minimumSize: const Size(38, 38),
          maximumSize: const Size(38, 38),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
          side: BorderSide(
            color: onDark
                ? Colors.white.withValues(alpha: 0.10)
                : AppTheme.inputBorder.withValues(alpha: 0.24),
            width: 0.8,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => IconButtonTheme(
        data: buttonTheme,
        child: child,
      );
}

class ThemedAppBar extends StatelessWidget implements PreferredSizeWidget {
  final PreferredSizeWidget child;

  const ThemedAppBar({super.key, required this.child});

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) => AppBarIconButtonTheme(child: child);
}
