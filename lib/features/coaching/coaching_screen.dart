import 'package:flutter/material.dart';

import 'screens/batches_screen.dart';
import 'screens/coaching_dashboard_screen.dart';
import 'screens/collect_fee_screen.dart';

class CoachingScreen extends StatelessWidget {
  const CoachingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child:
                    Image.asset('assets/app_logo.png', width: 32, height: 32),
              ),
              const SizedBox(width: 10),
              const Text('Coaching'),
            ],
          ),
          bottom: const TabBar(tabs: [
            Tab(text: 'Collect Fee'),
            Tab(text: 'Dashboard'),
            Tab(text: 'Batches'),
          ]),
        ),
        body: const TabBarView(children: [
          CollectFeeScreen(),
          CoachingDashboardScreen(),
          BatchesScreen(),
        ]),
      ),
    );
  }
}
