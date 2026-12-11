import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_semantic_colors.dart';
import '../widgets/exit_confirmation_dialog.dart';

/// Main application shell providing persistent bottom navigation.
///
/// Uses go_router's [ShellRoute] pattern: the [child] parameter
/// receives the currently active tab page, while the custom animated bottom
/// navigation bar remains visible across all tabs with a gliding top indicator
/// line and subtle glow pulse on selection (Option 3, purely visual).
///
/// Also intercepts root back navigation when no pushed page or modal covers the
/// shell so the user is asked for confirmation before exiting the app.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.child});

  /// The routed page content displayed above the navigation bar.
  final Widget child;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool _isExitDialogOpen = false;

  /// Determines the active tab index from the current route location.
  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    if (location.startsWith(AppRouter.insightsPath)) return 1;
    if (location.startsWith(AppRouter.discountsPath)) return 2;
    if (location.startsWith(AppRouter.settingsPath)) return 3;
    return 0; // Default to home
  }

  /// Navigates to the tab at [index].
  void _onDestinationSelected(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go(AppRouter.homePath);
      case 1:
        context.go(AppRouter.insightsPath);
      case 2:
        context.go(AppRouter.discountsPath);
      case 3:
        context.go(AppRouter.settingsPath);
    }
  }

  Future<void> _handleExitRequest() async {
    if (_isExitDialogOpen) return;
    _isExitDialogOpen = true;
    try {
      final shouldExit = await showExitConfirmationDialog(context);
      if (shouldExit && mounted) {
        await SystemNavigator.pop();
      }
    } finally {
      _isExitDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final currentIndex = _currentIndex(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleExitRequest();
      },
      child: Scaffold(
        body: widget.child,
        bottomNavigationBar: _GlideGlowBottomNavBar(
          selectedIndex: currentIndex,
          onSelected: (index) => _onDestinationSelected(context, index),
          items: [
            _NavItemData(
              icon: Icons.home_outlined,
              selectedIcon: Icons.home_rounded,
              label: l10n.navHome,
            ),
            _NavItemData(
              icon: Icons.insights_outlined,
              selectedIcon: Icons.insights_rounded,
              label: l10n.navInsights,
            ),
            _NavItemData(
              icon: Icons.local_offer_outlined,
              selectedIcon: Icons.local_offer_rounded,
              label: l10n.navDiscounts,
            ),
            _NavItemData(
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings_rounded,
              label: l10n.navSettings,
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItemData {
  const _NavItemData({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _GlideGlowBottomNavBar extends StatelessWidget {
  const _GlideGlowBottomNavBar({
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<_NavItemData> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;
    final glideDuration = AppSemanticColors.motionDuration(
      context,
      const Duration(milliseconds: 200),
    );

    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: semantic.cardBorder, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final count = items.length;
                final slotWidth =
                    count > 0 ? constraints.maxWidth / count : 0.0;
                final lineWidth = (slotWidth * 0.42).clamp(28.0, 56.0);
                final lineStart = selectedIndex * slotWidth +
                    math.max(0.0, (slotWidth - lineWidth) / 2);

                return Stack(
                  children: [
                    AnimatedPositionedDirectional(
                      duration: glideDuration,
                      curve: Curves.easeOutCubic,
                      top: 0,
                      start: lineStart,
                      width: lineWidth,
                      height: 3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(3),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.28,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(count, (index) {
                        final item = items[index];
                        return Expanded(
                          child: _GlideGlowNavItem(
                            item: item,
                            selected: index == selectedIndex,
                            onTap: () => onSelected(index),
                          ),
                        );
                      }),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _GlideGlowNavItem extends StatefulWidget {
  const _GlideGlowNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItemData item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_GlideGlowNavItem> createState() => _GlideGlowNavItemState();
}

class _GlideGlowNavItemState extends State<_GlideGlowNavItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseProgress;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _pulseProgress = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(covariant _GlideGlowNavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.selected && widget.selected) {
      _triggerPulse();
    }
  }

  void _triggerPulse() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulseController.value = 0;
      return;
    }
    _pulseController.forward(from: 0);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = widget.selected;
    final activeColor = theme.colorScheme.primary;
    final inactiveColor = theme.colorScheme.onSurfaceVariant;
    final iconScaleDuration = AppSemanticColors.motionDuration(
      context,
      const Duration(milliseconds: 180),
    );

    return Semantics(
      selected: selected,
      button: true,
      label: widget.item.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          _triggerPulse();
          widget.onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 28,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _pulseProgress,
                        builder: (context, _) {
                          final t = _pulseProgress.value;
                          if (t <= 0 || t >= 1) {
                            return const SizedBox.shrink();
                          }
                          final scale = 0.55 + (t * 0.90);
                          final opacity = (1.0 - t) * 0.30;
                          return Transform.scale(
                            scale: scale,
                            child: Opacity(
                              opacity: opacity.clamp(0.0, 1.0),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: activeColor,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    AnimatedScale(
                      scale: selected ? 1.08 : 1.0,
                      duration: iconScaleDuration,
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        selected ? widget.item.selectedIcon : widget.item.icon,
                        size: 23,
                        color: selected ? activeColor : inactiveColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Text(
                widget.item.label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected ? activeColor : inactiveColor,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
