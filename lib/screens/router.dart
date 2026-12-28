import 'admin_system.dart';
import 'cash.dart';
import 'staff.dart';
import 'docs.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/kit.dart';
import '../ui/motion.dart';
import 'content.dart';
import 'home.dart';
import 'books.dart';
import 'finance.dart';
import 'finance_desks.dart';
import 'invoices.dart';
import 'records.dart';
import 'inventory.dart';
import 'inbox.dart';
import 'jobs.dart';
import 'money.dart';
import 'new_job.dart';
import 'customers.dart';
import 'settings.dart';
import 'hand_over.dart';
import 'payroll.dart';
import 'aid.dart';
import 'governance.dart';
import 'people.dart';
import 'order_detail.dart';
import 'job.dart';
import 'me.dart';
import 'scan.dart';
import 'work.dart';

/// The admin frame's own navigator: pages open inside it, behind which the menu waits.
final shellNav = GlobalKey<NavigatorState>();

/// The native page for a website admin link.
Widget pageFor(String href) {
  final u = Uri.parse(href);
  final p = u.pathSegments;
  final q = u.queryParameters;
  final path = u.path;
  if (path == '/admin' || path == '/admin/') return const HomeScreen();
  if (path == '/admin/jobs' || path == '/admin/requests' || path == '/admin/orders') {
    return JobsPage(step: q['step'], division: q['division'], q: q['q'], owes: q['owes'] == '1');
  }
  if (path == '/admin/jobs/new' || path == '/admin/requests/new') return NewJobPage(leadId: q['lead'], customerId: q['customer']);
  if (p.length == 3 && (p[1] == 'jobs' || p[1] == 'requests')) return JobPage(id: p[2], pay: q['pay'] == '1');
  // An order opens its job; orders made without a request keep their own page.
  if (p.length == 3 && p[1] == 'orders') return OrderToJob(id: p[2], fallback: () => OrderDetailScreen(id: p[2]));
  if (path == '/admin/scan') return HandOverPage(code: q['code'], job: q['job']);
  if (path == '/admin/approvals') return const ApprovalsPage();
  if (path == '/admin/customers') return const CustomersPage();
  if (path == '/admin/customers/new') return const NewCustomerPage();
  if (p.length == 3 && p[1] == 'customers') return CustomerPage(id: p[2]);
  if (path == '/admin/money') return const MoneyPage();
  if (path == '/admin/money/cash') return const CashCountPage();
  if (path == '/admin/money/where') return const WhereMoneyIsPage();
  if (path == '/admin/notifications') return const InboxPage();
  if (path == '/admin/pricing') return const PricingPage();
  if (p.length == 3 && p[1] == 'content') return ContentListPage(type: p[2]);
  if (p.length == 4 && p[1] == 'content') return ContentEditPage(type: p[2], id: p[3]);
  if (path == '/admin/finance') return FinancePage(query: q);
  // Old statement links: the statements are tabs on Finance now (finance/reports/page.js redirects the same way).
  if (path == '/admin/finance/reports') return FinancePage(query: {...q, 'view': q['view'] ?? 'pl'});
  if (path == '/admin/finance/invoices') return InvoicesPage(start: q['view'] == 'debtors' ? 'debtors' : 'open');
  if (path == '/admin/finance/books') return BooksPage(query: q);
  if (path == '/admin/finance/records') return RecordsPage(query: q);
  if (path == '/admin/inventory') return InventoryPage(tab: q['tab']);
  if (path == '/admin/payroll') return PayrollPage(tab: q['tab']);
  if (path == '/admin/aid') return const AidPage();
  if (path == '/admin/donations') return const DonationsPage();
  if (path == '/admin/privacy') return const PrivacyPage();
  if (path == '/admin/users') return const StaffPage();
  if (p.length == 3 && p[1] == 'users') return PersonPage(uid: p[2]);
  if (p.length == 4 && p[1] == 'orders' && p[3] == 'label') return JobLabelPage(id: p[2]);
  if (p.length == 3 && p[1] == 'pay') return PayslipPage(id: p[2]);
  if (path == '/admin/settings') return const SettingsHome();
  if (path == '/admin/settings/company') return const SettingsPage();
  if (path == '/admin/activity') return const ActivityPage();
  if (path == '/admin/system') return const SystemPage();
  if (path == '/admin/governance') return GovernancePage(tab: q['tab']);
  if (path == '/admin/people') return const PeoplePage();
  if (p.length == 3 && p[1] == 'payroll') return PayRunPage(id: p[2]);
  if (path == '/admin/finance/payments') return const PaymentsPage();
  if (path == '/admin/finance/ledger') return const LedgerPage();
  if (path == '/admin/finance/expenses') return ExpensesPage(startNew: q['new'] == '1');
  if (p.length == 4 && p[2] == 'invoices') return InvoicePage(id: p[3], query: q);
  if (path == '/admin/me') return const MyProfilePage();
  if (path == '/admin/me/pay') return const MyPayPage();
  if (path == '/admin/security') return const SecurityPage();
  if (p.length == 4 && p[0] == 'v') return VerifyScreen(kind: p[1], keyRef: p[2], sig: p[3]);
  return PageNotFound(path: path);
}

/// Going deeper, the new page slides in from the right while the one before it moves a little to the left; going back
/// plays the same the other way. A section of the menu ([tab]) comes forward instead, since it is not deeper.
Route<void> routeFor(String href, {bool tab = false}) => PageRouteBuilder(
      settings: RouteSettings(name: href),
      transitionDuration: Motion.page,
      reverseTransitionDuration: Motion.pageBack,
      pageBuilder: (_, _, _) => _Framed(pageFor(href)),
      transitionsBuilder: (context, a, over, child) {
        if (Motion.calm(context)) return FadeTransition(opacity: a, child: child);
        return AnimatedBuilder(
          animation: Listenable.merge([a, over]),
          child: child,
          builder: (_, child) {
            final t = Motion.arrive.transform(a.value), o = Motion.arrive.transform(over.value);
            return Opacity(
              opacity: (t * 1.6).clamp(0, 1),
              child: Transform.translate(
                offset: Offset((tab ? 0 : 72 * (1 - t)) - 36 * o, 0),
                child: Transform.scale(scale: tab ? .95 + .05 * t : 1, child: child),
              ),
            );
          },
        );
      },
    );

/// A finished step that takes the whole screen (a receipt) rises from the bottom.
Route<R> riseRoute<R>(Widget page) => PageRouteBuilder<R>(
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: Motion.pageBack,
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (context, a, _, child) {
        final t = CurvedAnimation(parent: a, curve: Motion.arrive, reverseCurve: Curves.easeIn);
        return Motion.calm(context)
            ? FadeTransition(opacity: a, child: child)
            : SlideTransition(position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(t), child: child);
      },
    );

/// Keeps clear of the status bar here, not in the frame, so that a sheet's shade covers the whole screen.
class _Framed extends StatelessWidget {
  const _Framed(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(color: C.of(context).canvas, child: SafeArea(bottom: false, child: child));
}

/// Opens an admin link (as the website writes them) on its native page, inside the frame when there is one.
/// `tab`: a section of the menu, which starts again from Home (Home itself goes back to the first page).
Future<void> openHref(BuildContext context, String href, {bool tab = false}) async {
  final nav = shellNav.currentState ?? Navigator.of(context);
  if (tab && href == '/admin') {
    nav.popUntil((r) => r.isFirst);
  } else if (tab) {
    nav.pushAndRemoveUntil(routeFor(href, tab: true), (r) => r.isFirst);
  } else {
    await nav.push(routeFor(href));
  }
}

/// A link that matches no page of the admin (the website would show its not-found page).
class PageNotFound extends StatelessWidget {
  const PageNotFound({super.key, required this.path});
  final String path;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        const PageHeader(),
        const SizedBox(height: 16),
        EmptyState(icon: 'info', title: 'Page not found', body: 'Nothing opens at $path. Go back, or use the menu.'),
      ]);
}
