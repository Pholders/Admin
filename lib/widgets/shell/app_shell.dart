import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../admin/detail_host.dart';
import '../sidebar/app_sidebar.dart';
import '../top_bar/top_bar.dart';

/// Every screen (Dashboard, Patients, All Orders, Returns, ...) shares the
/// same frame: sidebar on the left, a rounded teal content panel on the
/// right with the top bar pinned above a scrollable body. Building this
/// once means new screens only need to supply a breadcrumb label and body.
class AppShell extends StatelessWidget {
  final String currentPage;
  final Widget body;

  const AppShell({super.key, required this.currentPage, required this.body});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppSidebar(),
            Expanded(
              child: Column(children: [
                // The bell and the admin's menu sit in the window's corner,
                // above the content panel.
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 16, 0),
                  child: Align(alignment: Alignment.centerRight, child: TopBarActions()),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.contentBackground,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TopBar(breadcrumbTrail: 'Pholders', currentPage: currentPage),
                          const SizedBox(height: 24),
                          // Record details open here in place of the screen's table.
                          Expanded(child: AdminDetailHost(child: body)),
                        ],
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
