import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'coaching_controller.dart';
import 'data/coaching_repository.dart';

import 'screens/batches_screen.dart';
import 'screens/coaching_dashboard_screen.dart';
import 'screens/collect_fee_screen.dart';

class CoachingScreen extends StatelessWidget {
  const CoachingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/app_logo.png',
                  width: 32,
                  height: 32,
                ),
              ),
              const SizedBox(width: 10),
              const Text('Coaching'),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.surfaceContainerHighest,
                  shape: const StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: TabBar(
                    dividerHeight: 0,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: ShapeDecoration(
                      color: colors.primary,
                      shape: const StadiumBorder(),
                    ),
                    splashBorderRadius: BorderRadius.circular(24),
                    labelColor: colors.onPrimary,
                    unselectedLabelColor: colors.onSurfaceVariant,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    tabs: const [
                      Tab(text: 'Collect Fee'),
                      Tab(text: 'Dashboard'),
                      Tab(text: 'Batches'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        body: Column(
          children: [
            if (context.select<CoachingController, bool>((c) => c.loadFailed))
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    CoachingRepository.loadFailedMessage,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            const Expanded(
              child: TabBarView(
                children: [
                  CollectFeeScreen(),
                  CoachingDashboardScreen(),
                  BatchesScreen(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
