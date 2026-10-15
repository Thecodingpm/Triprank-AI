import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/features/ai_coach/viewmodel/ai_coach_viewmodel.dart';
import 'package:trip_pulse_ai/ui/ai_coach/widgets/trip_feedback_view.dart';
import 'package:trip_pulse_ai/ui/ai_coach/widgets/daily_insights_view.dart';
import 'package:trip_pulse_ai/ui/ai_coach/widgets/weekly_report_view.dart';
import 'package:trip_pulse_ai/ui/widgets/premium_gate.dart';

class AiCoachScreen extends ConsumerStatefulWidget {
  const AiCoachScreen({super.key});

  @override
  ConsumerState<AiCoachScreen> createState() => _AiCoachScreenState();
}

class _AiCoachScreenState extends ConsumerState<AiCoachScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  static const _tabs = [
    CoachTab.tripReport,
    CoachTab.dailyInsights,
    CoachTab.weeklyReport,
    CoachTab.tips,
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        ref.read(aiCoachProvider.notifier).setTab(_tabs[_tabController.index]);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiCoachProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A14),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF7C6FF7), Color(0xFF00F5D4)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF7C6FF7).withValues(alpha: 0.3),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: const Icon(
                Icons.psychology,
                size: 16,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'AI Coach',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(
              Icons.refresh,
              size: 20,
              color: Colors.white.withValues(alpha: 0.5),
            ),
            onPressed: () => ref.read(aiCoachProvider.notifier).loadAll(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: const Color(0xFF7C6FF7),
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withValues(alpha: 0.35),
          labelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          dividerColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tabs: const [
            Tab(text: 'Trip Report'),
            Tab(text: 'Daily'),
            Tab(text: 'Weekly'),
            Tab(text: 'Tips'),
          ],
        ),
      ),
      body: PremiumGate(
        feature: PremiumFeature.aiCoachReports,
        child: state.isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  color: Color(0xFF7C6FF7),
                  strokeWidth: 2,
                ),
              )
            : state.errorMessage != null
            ? _ErrorView(
                message: state.errorMessage!,
                onRetry: () => ref.read(aiCoachProvider.notifier).loadAll(),
              )
            : TabBarView(
                controller: _tabController,
                children: [
                  // Trip Report tab
                  state.tripReport != null
                      ? TripFeedbackView(report: state.tripReport!)
                      : _EmptyTab(
                          icon: Icons.route,
                          label: 'No trips yet',
                          subtitle: 'Complete a trip to see your report',
                        ),

                  // Daily Insights tab
                  state.dailyReport != null
                      ? DailyInsightsView(report: state.dailyReport!)
                      : _EmptyTab(
                          icon: Icons.today,
                          label: 'No daily data',
                          subtitle: 'Drive today to see insights',
                        ),

                  // Weekly Report tab
                  state.weeklyReport != null
                      ? WeeklyReportView(report: state.weeklyReport!)
                      : _EmptyTab(
                          icon: Icons.calendar_today,
                          label: 'No weekly data',
                          subtitle: 'Drive this week to see your report',
                        ),

                  // Tips tab
                  _TipsView(tips: state.improvementTips),
                ],
              ),
      ),
    );
  }
}

// ─── Tips View ────────────────────────────────────────────
class _TipsView extends StatelessWidget {
  final List<String> tips;
  const _TipsView({required this.tips});

  @override
  Widget build(BuildContext context) {
    if (tips.isEmpty) {
      return _EmptyTab(
        icon: Icons.lightbulb_outline,
        label: 'No tips yet',
        subtitle: 'Complete a trip to get personalized tips',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: tips.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF7C6FF7).withValues(alpha: 0.1),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF7C6FF7).withValues(alpha: 0.15),
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF7C6FF7),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  tips[index],
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withValues(alpha: 0.75),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─── Empty Tab ────────────────────────────────────────────
class _EmptyTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  const _EmptyTab({
    required this.icon,
    required this.label,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 56, color: Colors.white.withValues(alpha: 0.12)),
          const SizedBox(height: 16),
          Text(
            label,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.25),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Error View ───────────────────────────────────────────
class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Colors.white.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 16),
            Text(
              'Something went wrong',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.3),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF7C6FF7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
