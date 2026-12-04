import 'package:flutter/material.dart';

import '../router/app_routes.dart';
import '../theme/app_theme_extension.dart';

/// Role variants determining shell layout and navigation destinations.
enum ShellRole {
  applicant,
  volunteer,
  reception,
  admin,
}

/// Single destination item rendered in bottom pill, navigation rail, or desktop sidebar.
class ShellDestination {
  const ShellDestination({
    required this.label,
    required this.route,
    required this.icon,
    required this.selectedIcon,
    required this.matchPrefixes,
    this.showBadge = false,
  });

  final String label;
  final String route;
  final IconData icon;
  final IconData selectedIcon;
  final List<String> matchPrefixes;
  final bool showBadge;
}

/// Returns the ordered navigation destinations for a given [ShellRole].
List<ShellDestination> destinationsForRole(ShellRole role) {
  switch (role) {
    case ShellRole.applicant:
      return const [
        ShellDestination(
          label: 'Home',
          route: AppRoutes.applicantHome,
          icon: Icons.home_outlined,
          selectedIcon: Icons.home_rounded,
          matchPrefixes: [AppRoutes.applicantHome],
        ),
        ShellDestination(
          label: 'Apply',
          route: AppRoutes.applicantApply,
          icon: Icons.add_circle_outline_rounded,
          selectedIcon: Icons.add_circle_rounded,
          matchPrefixes: [AppRoutes.applicantApply],
        ),
        ShellDestination(
          label: 'My cases',
          route: AppRoutes.applicantCases,
          icon: Icons.folder_outlined,
          selectedIcon: Icons.folder_rounded,
          matchPrefixes: [AppRoutes.applicantCases],
        ),
        ShellDestination(
          label: 'Alerts',
          route: AppRoutes.notifications,
          icon: Icons.notifications_outlined,
          selectedIcon: Icons.notifications_rounded,
          matchPrefixes: [AppRoutes.notifications],
          showBadge: true,
        ),
        ShellDestination(
          label: 'Profile',
          route: AppRoutes.profile,
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
          matchPrefixes: [AppRoutes.profile],
        ),
      ];
    case ShellRole.volunteer:
      return const [
        ShellDestination(
          label: 'Home',
          route: AppRoutes.volunteerHome,
          icon: Icons.home_outlined,
          selectedIcon: Icons.home_rounded,
          matchPrefixes: [AppRoutes.volunteerHome],
        ),
        ShellDestination(
          label: 'Tasks',
          route: AppRoutes.volunteerTasks,
          icon: Icons.assignment_outlined,
          selectedIcon: Icons.assignment_rounded,
          matchPrefixes: [AppRoutes.volunteerTasks],
        ),
        ShellDestination(
          label: 'Alerts',
          route: AppRoutes.notifications,
          icon: Icons.notifications_outlined,
          selectedIcon: Icons.notifications_rounded,
          matchPrefixes: [AppRoutes.notifications],
          showBadge: true,
        ),
        ShellDestination(
          label: 'Profile',
          route: AppRoutes.profile,
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
          matchPrefixes: [AppRoutes.profile],
        ),
      ];
    case ShellRole.reception:
    case ShellRole.admin:
      return [
        const ShellDestination(
          label: 'Dashboard',
          route: AppRoutes.receptionDashboard,
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard_rounded,
          matchPrefixes: [AppRoutes.receptionDashboard],
        ),
        const ShellDestination(
          label: 'Cases',
          route: AppRoutes.receptionCases,
          icon: Icons.inbox_outlined,
          selectedIcon: Icons.inbox_rounded,
          matchPrefixes: [AppRoutes.receptionCases],
        ),
        const ShellDestination(
          label: 'Volunteers',
          route: AppRoutes.receptionVolunteers,
          icon: Icons.groups_outlined,
          selectedIcon: Icons.groups_rounded,
          matchPrefixes: [AppRoutes.receptionVolunteers],
        ),
        if (role == ShellRole.admin)
          const ShellDestination(
            label: 'Users',
            route: AppRoutes.adminUsers,
            icon: Icons.admin_panel_settings_outlined,
            selectedIcon: Icons.admin_panel_settings_rounded,
            matchPrefixes: [AppRoutes.adminUsers, '/admin/staff'],
          ),
        const ShellDestination(
          label: 'Alerts',
          route: AppRoutes.notifications,
          icon: Icons.notifications_outlined,
          selectedIcon: Icons.notifications_rounded,
          matchPrefixes: [AppRoutes.notifications],
          showBadge: true,
        ),
        const ShellDestination(
          label: 'Profile',
          route: AppRoutes.profile,
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
          matchPrefixes: [AppRoutes.profile],
        ),
      ];
  }
}

/// Finds the active destination index matching the current route [location].
int matchDestinationIndex(
  List<ShellDestination> destinations,
  String location,
) {
  for (var i = 0; i < destinations.length; i++) {
    for (final prefix in destinations[i].matchPrefixes) {
      if (location == prefix || location.startsWith('$prefix/')) {
        return i;
      }
    }
  }
  return 0;
}

/// Floating pill bottom navigation shell used by Applicant and Volunteer roles.
/// Mobile-first (360px) while remaining cleanly centered on wider viewports.
class FloatingPillShell extends StatelessWidget {
  const FloatingPillShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    required this.child,
    this.unreadAlertsCount = 0,
  });

  final List<ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final Widget child;
  final int unreadAlertsCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 84),
              child: child,
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: appTheme.borderColor),
                      boxShadow: appTheme.elevatedShadow,
                    ),
                    child: Row(
                      children: List.generate(destinations.length, (index) {
                        final dest = destinations[index];
                        final isSelected = index == selectedIndex;

                        return Expanded(
                          child: Semantics(
                            selected: isSelected,
                            button: true,
                            label: dest.label,
                            child: InkWell(
                              onTap: () => onSelectDestination(index),
                              borderRadius: BorderRadius.circular(24),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOut,
                                constraints: const BoxConstraints(minHeight: 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? appTheme.primarySoft
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _DestinationIcon(
                                      icon: isSelected
                                          ? dest.selectedIcon
                                          : dest.icon,
                                      color: isSelected
                                          ? theme.colorScheme.primary
                                          : theme.textTheme.bodySmall?.color,
                                      badgeCount: dest.showBadge
                                          ? unreadAlertsCount
                                          : 0,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      dest.label,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        fontSize: 11,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? theme.colorScheme.primary
                                            : theme.textTheme.bodySmall?.color,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Adaptive staff shell used by Reception and Admin roles.
/// - Mobile (`width < 600`): Bottom navigation bar
/// - Tablet (`600 <= width <= 1024`): Navigation rail
/// - Desktop (`width > 1024`): Expanded sidebar + max content width 1200
class AdaptiveStaffShell extends StatelessWidget {
  const AdaptiveStaffShell({
    super.key,
    required this.role,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    required this.child,
    this.unreadAlertsCount = 0,
    this.sidebarAction,
    this.railAction,
  });

  final ShellRole role;
  final List<ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final Widget child;
  final int unreadAlertsCount;
  final Widget? sidebarAction;
  final Widget? railAction;

  static const double _mobileBreakpoint = 600;
  static const double _desktopBreakpoint = 1024;
  static const double _maxContentWidth = 1200;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    if (width < _mobileBreakpoint) {
      return _MobileBottomNavLayout(
        destinations: destinations,
        selectedIndex: selectedIndex,
        onSelectDestination: onSelectDestination,
        unreadAlertsCount: unreadAlertsCount,
        child: child,
      );
    }

    if (width <= _desktopBreakpoint) {
      return _TabletRailLayout(
        destinations: destinations,
        selectedIndex: selectedIndex,
        onSelectDestination: onSelectDestination,
        unreadAlertsCount: unreadAlertsCount,
        railAction: railAction,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: child,
          ),
        ),
      );
    }

    return _DesktopSidebarLayout(
      roleLabel: role == ShellRole.admin ? 'Admin Console' : 'Reception Desk',
      destinations: destinations,
      selectedIndex: selectedIndex,
      onSelectDestination: onSelectDestination,
      unreadAlertsCount: unreadAlertsCount,
      sidebarAction: sidebarAction,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxContentWidth),
          child: child,
        ),
      ),
    );
  }
}

class _MobileBottomNavLayout extends StatelessWidget {
  const _MobileBottomNavLayout({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    required this.unreadAlertsCount,
    required this.child,
  });

  final List<ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final int unreadAlertsCount;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: appTheme.borderColor, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelectDestination,
          backgroundColor: theme.colorScheme.surface,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: destinations.map((dest) {
            return NavigationDestination(
              icon: _DestinationIcon(
                icon: dest.icon,
                color: theme.textTheme.bodySmall?.color,
                badgeCount: dest.showBadge ? unreadAlertsCount : 0,
              ),
              selectedIcon: _DestinationIcon(
                icon: dest.selectedIcon,
                color: theme.colorScheme.primary,
                badgeCount: dest.showBadge ? unreadAlertsCount : 0,
              ),
              label: dest.label,
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _TabletRailLayout extends StatelessWidget {
  const _TabletRailLayout({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    required this.unreadAlertsCount,
    required this.child,
    this.railAction,
  });

  final List<ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final int unreadAlertsCount;
  final Widget child;
  final Widget? railAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Scaffold(
      body: Row(
        children: [
          SafeArea(
            child: NavigationRail(
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelectDestination,
              labelType: NavigationRailLabelType.all,
              minWidth: 76,
              leading: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: appTheme.heroGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.volunteer_activism_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  if (railAction != null) ...[
                    const SizedBox(height: 12),
                    railAction!,
                  ],
                  const SizedBox(height: 12),
                ],
              ),
              destinations: destinations.map((dest) {
                return NavigationRailDestination(
                  icon: _DestinationIcon(
                    icon: dest.icon,
                    color: theme.textTheme.bodySmall?.color,
                    badgeCount: dest.showBadge ? unreadAlertsCount : 0,
                  ),
                  selectedIcon: _DestinationIcon(
                    icon: dest.selectedIcon,
                    color: theme.colorScheme.primary,
                    badgeCount: dest.showBadge ? unreadAlertsCount : 0,
                  ),
                  label: Text(dest.label),
                );
              }).toList(),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: appTheme.borderColor),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _DesktopSidebarLayout extends StatelessWidget {
  const _DesktopSidebarLayout({
    required this.roleLabel,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelectDestination,
    required this.unreadAlertsCount,
    required this.child,
    this.sidebarAction,
  });

  final String roleLabel;
  final List<ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelectDestination;
  final int unreadAlertsCount;
  final Widget child;
  final Widget? sidebarAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 248,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(
                right: BorderSide(color: appTheme.borderColor, width: 1),
              ),
            ),
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            gradient: appTheme.heroGradient,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.volunteer_activism_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'RaahAI',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                roleLabel,
                                style: theme.textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (sidebarAction != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: sidebarAction!,
                    ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      itemCount: destinations.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final dest = destinations[index];
                        final isSelected = index == selectedIndex;

                        return InkWell(
                          onTap: () => onSelectDestination(index),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? appTheme.primarySoft
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                _DestinationIcon(
                                  icon: isSelected
                                      ? dest.selectedIcon
                                      : dest.icon,
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : theme.textTheme.bodySmall?.color,
                                  badgeCount: dest.showBadge
                                      ? unreadAlertsCount
                                      : 0,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    dest.label,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? theme.colorScheme.primary
                                          : theme.textTheme.bodyMedium?.color,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _DestinationIcon extends StatelessWidget {
  const _DestinationIcon({
    required this.icon,
    required this.color,
    required this.badgeCount,
  });

  final IconData icon;
  final Color? color;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final appTheme = context.appTheme;

    if (badgeCount <= 0) {
      return Icon(icon, size: 22, color: color);
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, size: 22, color: color),
        Positioned(
          top: -4,
          right: -6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: appTheme.statusObjectionRaised,
              borderRadius: BorderRadius.circular(10),
            ),
            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
            child: Text(
              badgeCount > 99 ? '99+' : '$badgeCount',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
