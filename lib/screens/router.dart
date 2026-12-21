import 'admin_system.dart';
import 'docs.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/kit.dart';
import 'content.dart';
import 'home.dart';
import 'books.dart';
import 'finance.dart';
import 'finance_desks.dart';
import 'invoices.dart';
import 'records.dart';
import 'inventory.dart';
import 'payroll.dart';
import 'aid.dart';
import 'governance.dart';
import 'people.dart';
import 'hub.dart';
import 'new_request.dart';
import 'order_detail.dart';
import 'orders.dart';
import 'job.dart';
import 'marketing.dart';
import 'me.dart';
import 'reports.dart';
import 'request_detail.dart';
import 'requests.dart';
import 'scan.dart';
import 'targets.dart';
import 'tasks.dart';
import 'work.dart';

/// The admin frame's own navigator: pages open inside it, so the top bar and bottom tabs stay, as on the website.
final shellNav = GlobalKey<NavigatorState>();

/// The native page for a website admin link.
Widget pageFor(String href) {
  final u = Uri.parse(href);
  final p = u.pathSegments;
  final q = u.queryParameters;
  final path = u.path;
  if (path == '/admin' || path == '/admin/') return const HomeScreen();
  if (path == '/admin/requests/new') return NewRequestScreen(leadId: q['lead']);
  if (path == '/admin/requests') return RequestsPage(status: q['status'], division: q['division'], source: q['source']);
  if (p.length == 3 && p[1] == 'requests') return RequestDetailScreen(id: p[2]);
  if (path == '/admin/orders') return OrdersPage(division: q['division']);
  // The website opens an order's job page (21 Dec 2026); orders made without a request keep their own page.
  if (p.length == 3 && p[1] == 'orders') return OrderToJob(id: p[2], fallback: () => OrderDetailScreen(id: p[2]));
  if (path == '/admin/tasks') return const TasksScreen();
  if (path == '/admin/scan') return const ScanScreen();
  if (p.length == 3 && p[1] == 'hub') return HubPage(hub: p[2]);
  if (path == '/admin/targets') return TargetsPage(month: q['month']);
  if (path == '/admin/reports') return const ReportsPage();
  if (p.length == 4 && p[1] == 'reports') return ReportPage(division: p[2], month: p[3]);
  if (path == '/admin/approvals') return const ApprovalsPage();
  if (path == '/admin/customers') return const CustomersPage();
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
  if (path == '/admin/users') return const UsersPage();
  if (p.length == 4 && p[1] == 'orders' && p[3] == 'label') return JobLabelPage(id: p[2]);
  if (p.length == 3 && p[1] == 'pay') return PayslipPage(id: p[2]);
  if (path == '/admin/roles') return const RolesPage();
  if (path == '/admin/settings') return const SettingsPage();
  if (path == '/admin/activity') return const ActivityPage();
  if (path == '/admin/system') return const SystemPage();
  if (path == '/admin/governance') return GovernancePage(tab: q['tab']);
  if (path == '/admin/people') return const PeoplePage();
  if (path == '/admin/leave') return LeavePage(tab: q['tab']);
  if (path == '/admin/recruitment') return RecruitmentPage(tab: q['tab']);
  if (p.length == 3 && p[1] == 'payroll') return PayRunPage(id: p[2]);
  if (path == '/admin/finance/payments') return const PaymentsPage();
  if (path == '/admin/finance/ledger') return const LedgerPage();
  if (path == '/admin/finance/expenses') return const ExpensesPage();
  if (path == '/admin/finance/budgets') return BudgetsPage(month: q['month']);
  if (p.length == 4 && p[2] == 'invoices') return InvoicePage(id: p[3], query: q);
  if (path == '/admin/marketing') return const MarketingPage();
  if (p.length == 3 && p[1] == 'marketing') return MarketingPage(view: p[2]);
  if (path == '/admin/me') return const MyProfilePage();
  if (path == '/admin/me/pay') return const MyPayPage();
  if (path == '/admin/security') return const SecurityPage();
  if (p.length == 4 && p[0] == 'v') return VerifyScreen(kind: p[1], keyRef: p[2], sig: p[3]);
  return PageNotFound(path: path);
}

Route<void> routeFor(String href) => MaterialPageRoute(settings: RouteSettings(name: href), builder: (_) => _Framed(pageFor(href)));

class _Framed extends StatelessWidget {
  const _Framed(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(color: C.of(context).canvas, child: child);
}

/// Opens an admin link (as the website writes them) on its native page, inside the frame when there is one.
/// `tab`: a bottom tab, which starts again from Home (Home itself goes back to the first page).
Future<void> openHref(BuildContext context, String href, {bool tab = false}) async {
  final nav = shellNav.currentState ?? Navigator.of(context);
  if (tab && href == '/admin') {
    nav.popUntil((r) => r.isFirst);
  } else if (tab) {
    nav.pushAndRemoveUntil(routeFor(href), (r) => r.isFirst);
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
        EmptyState(icon: 'info', title: 'Page not found', body: 'Nothing opens at $path. Go back, or use the menu on Home.'),
      ]);
}
