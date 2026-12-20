import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../state/trip_providers.dart';
import '../onboarding/mcp_setup_wizard.dart';

/// Interactive, non-intrusive welcome experience and feature tour
/// showcasing Trippy's core capabilities.
class WelcomeTourDialog extends ConsumerStatefulWidget {
  final bool isRevisit;

  const WelcomeTourDialog({super.key, this.isRevisit = false});

  /// Presents the welcome tour dialog.
  static Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    bool isRevisit = false,
  }) async {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => WelcomeTourDialog(isRevisit: isRevisit),
    );
  }

  @override
  ConsumerState<WelcomeTourDialog> createState() => _WelcomeTourDialogState();
}

class _WelcomeTourDialogState extends ConsumerState<WelcomeTourDialog> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const int _totalPages = 6;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onSkip() {
    ref.read(welcomeTourCompletedProvider.notifier).setCompleted(true);
    Navigator.of(context).pop();
  }

  void _onConnectAssistant() {
    ref.read(welcomeTourCompletedProvider.notifier).setCompleted(true);
    final navigator = Navigator.of(context)..pop();
    McpSetupWizard.show(navigator.context);
  }

  void _onNext() {
    if (_currentPage < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _onSkip();
    }
  }

  void _onBack() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isSmallScreen = size.width < 600;

    return Dialog(
      key: const ValueKey('welcome_tour_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isSmallScreen ? 12 : 40,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isSmallScreen ? double.infinity : 580,
          maxHeight: 680,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top App Bar / Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.luggage_rounded,
                      size: 20,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome to Trippy',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Your smart collaborative travel planner',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: const ValueKey('welcome_tour_skip_button'),
                    onPressed: _onSkip,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(
                      widget.isRevisit ? 'Close' : 'Skip',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Scrollable / Swipeable Tour Slides
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (idx) {
                  setState(() {
                    _currentPage = idx;
                  });
                },
                children: [
                  _buildSlide(
                    stepNumber: 1,
                    badgeText: 'DAY PLANNER',
                    badgeColor: AppColors.primary,
                    icon: Icons.view_agenda_rounded,
                    title: 'Visual 24-Hour Day Planner',
                    description: 'Organize each day visually with an hourly proportional timeline that adapts in real-time.',
                    highlights: const [
                      _HighlightItem(
                        icon: Icons.touch_app_rounded,
                        title: 'Drag & Resize',
                        subtitle: 'Long-press bottom handles to arm resize mode without interrupting smooth timeline scrolling.',
                      ),
                      _HighlightItem(
                        icon: Icons.expand_more_rounded,
                        title: 'Compact Header by Default',
                        subtitle: 'Maximizes timeline space on mobile. Double-tap the date or tap the down arrow to view wake-up & stay details.',
                      ),
                      _HighlightItem(
                        icon: Icons.add_circle_outline_rounded,
                        title: 'Smart Activity Sheet',
                        subtitle: 'Auto-suggests transit to and from airports and infers stay locations.',
                      ),
                    ],
                  ),
                  _buildSlide(
                    stepNumber: 2,
                    badgeText: 'ITINERARY & MAPS',
                    badgeColor: AppColors.stay,
                    icon: Icons.map_rounded,
                    title: 'Multi-Day Overview & Route Maps',
                    description: 'Seamlessly transition between day schedules, calendar overviews, and interactive geographic maps.',
                    highlights: const [
                      _HighlightItem(
                        icon: Icons.calendar_view_week_rounded,
                        title: 'Multi-View Itinerary',
                        subtitle: 'Toggle between Full multi-day cards, Compact summary view, and the Month Calendar.',
                      ),
                      _HighlightItem(
                        icon: Icons.pin_drop_rounded,
                        title: 'Interactive Map Route',
                        subtitle: 'Visualize sequenced city nodes with transit times, arrival badges, and stay markers.',
                      ),
                      _HighlightItem(
                        icon: Icons.timeline_rounded,
                        title: 'Timeline Breadcrumbs',
                        subtitle: 'Tap any destination along the bottom timeline to center and explore on Google Maps.',
                      ),
                    ],
                  ),
                  _buildSlide(
                    stepNumber: 3,
                    badgeText: 'STAYS & FLIGHTS',
                    badgeColor: AppColors.flight,
                    icon: Icons.flight_takeoff_rounded,
                    title: 'Logistics, Accommodations & Air Travel',
                    description: 'Keep all hotel reservations, flight numbers, terminals, and gap warnings perfectly organized.',
                    highlights: const [
                      _HighlightItem(
                        icon: Icons.hotel_rounded,
                        title: 'Multi-Day Stays',
                        subtitle: 'Track check-in/out dates, addresses, and confirmation codes with automatic stay continuity checks.',
                      ),
                      _HighlightItem(
                        icon: Icons.airplane_ticket_rounded,
                        title: 'Flight Tracking',
                        subtitle: 'Store flight times, departure/arrival airports, and night flight lodging transitions.',
                      ),
                      _HighlightItem(
                        icon: Icons.directions_car_rounded,
                        title: 'Airport Transfers',
                        subtitle: 'Directly link to/from airport ground transport activities with a single tap.',
                      ),
                    ],
                  ),
                  _buildSlide(
                    stepNumber: 4,
                    badgeText: 'TRAVEL TOGETHER',
                    badgeColor: AppColors.transport,
                    icon: Icons.groups_rounded,
                    title: 'Plan With Friends and Family',
                    description:
                        'Share one trip with your travel party, or link the trips of several parties into a group trip.',
                    highlights: const [
                      _HighlightItem(
                        icon: Icons.group_add_rounded,
                        title: 'Invite with a link or code',
                        subtitle:
                            'You choose who can edit and who can only look.',
                      ),
                      _HighlightItem(
                        icon: Icons.layers_outlined,
                        title: 'See the whole group',
                        subtitle:
                            'Look at your own plan, another party\'s, or everything combined. Private items stay private.',
                      ),
                      _HighlightItem(
                        icon: Icons.photo_library_outlined,
                        title: 'Photos in one place',
                        subtitle:
                            'Link everyone\'s photo albums to the trip.',
                      ),
                    ],
                  ),
                  _buildSlide(
                    stepNumber: 5,
                    badgeText: 'OFFLINE READY',
                    badgeColor: AppColors.attraction,
                    icon: Icons.offline_pin_rounded,
                    title: 'Travel Without Limits — 100% Offline',
                    description: 'Never worry about losing signal abroad. All itinerary data and files can be cached locally.',
                    highlights: const [
                      _HighlightItem(
                        icon: Icons.cloud_download_rounded,
                        title: 'One-Click Trip Cache',
                        subtitle: 'Download stays, flights, activities, and notes directly to local storage.',
                      ),
                      _HighlightItem(
                        icon: Icons.wallet_rounded,
                        title: 'Travel Wallet',
                        subtitle: 'Boarding passes, visas, and vouchers in one place. Its button appears at the top the day before you leave; until then, find it in the ⋮ menu.',
                      ),
                      _HighlightItem(
                        icon: Icons.sync_rounded,
                        title: 'Automatic Sync',
                        subtitle: 'Changes made offline automatically reconcile when internet access is restored.',
                      ),
                    ],
                  ),
                  _buildSlide(
                    stepNumber: 6,
                    badgeText: 'YOUR AI ASSISTANT',
                    badgeColor: AppColors.primary,
                    icon: Icons.auto_awesome_rounded,
                    title: 'Trippy works best with your AI assistant',
                    description: 'Connect the assistant you already use, such as ChatGPT or Claude, and it can plan and update your trips for you. Just ask in your own words.',
                    highlights: const [
                      _HighlightItem(
                        icon: Icons.chat_bubble_outline_rounded,
                        title: 'Ask instead of typing it all in',
                        subtitle: '"Add dinner on Friday at 8" or "What is missing on day 3?"',
                      ),
                      _HighlightItem(
                        icon: Icons.mail_outline_rounded,
                        title: 'Add Gmail too',
                        subtitle: 'With Gmail connected, your assistant finds flight, hotel and booking confirmations and adds them to your trip.',
                      ),
                    ],
                    action: FilledButton.icon(
                      key: const ValueKey('welcome_tour_connect_ai'),
                      onPressed: _onConnectAssistant,
                      icon: const Icon(Icons.link_rounded, size: 18),
                      label: const Text('Connect my assistant'),
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // Bottom Navigation Controls
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  // Page Indicators (Dots)
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(_totalPages, (index) {
                          final isActive = index == _currentPage;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            margin: const EdgeInsets.only(right: 6),
                            width: isActive ? 22 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? AppColors.primary
                                  : Colors.grey.shade300,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),

                  // Back Button
                  if (_currentPage > 0)
                    TextButton(
                      key: const ValueKey('welcome_tour_back_button'),
                      onPressed: _onBack,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      child: const Text('Back'),
                    ),

                  const SizedBox(width: 8),

                  // Next / Get Started Button
                  FilledButton.icon(
                    key: const ValueKey('welcome_tour_next_button'),
                    onPressed: _onNext,
                    icon: Icon(
                      _currentPage == _totalPages - 1
                          ? Icons.check_circle_rounded
                          : Icons.arrow_forward_rounded,
                      size: 16,
                    ),
                    label: Text(
                      _currentPage == _totalPages - 1
                          ? (widget.isRevisit ? 'Done' : 'Not now')
                          : 'Next',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlide({
    required int stepNumber,
    required String badgeText,
    required Color badgeColor,
    required IconData icon,
    required String title,
    required String description,
    required List<_HighlightItem> highlights,
    Widget? action,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: badgeColor.withValues(alpha: 0.3),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Step $stepNumber of $_totalPages',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: badgeColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          // Highlights List
          ...highlights.map(
            (h) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(h.icon, size: 16, color: badgeColor),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            h.title,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            h.subtitle,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _HighlightItem {
  final IconData icon;
  final String title;
  final String subtitle;

  const _HighlightItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
}
