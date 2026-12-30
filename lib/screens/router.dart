import 'admin_system.dart';
import 'cash.dart';
import 'spending.dart';
import 'staff.dart';
import 'docs.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/kit.dart';
import '../ui/motion.dart';
import 'content.dart';
import 'home.dart';
import 'books.dart';
import 'company_settings.dart';
import 'divisions.dart';
import 'finance.dart';
import 'finance_desks.dart';
import 'invoices.dart';
import 'records.dart';
import 'reports.dart';
import 'inventory.dart';
import 'inbox.dart';
import 'jobs.dart';
import 'money.dart';
import 'new_job.dart';
import 'customers.dart';
import 'settings.dart';
import 'site_pictures.dart';
import 'hand_over.dart';
import 'payroll.dart';
import 'paystack.dart';
import 'prices.dart';
import 'aid.dart';
import 'feedback.dart';
import 'governance.dart';
import 'people.dart';
import 'order_detail.dart';
import 'job.dart';
import 'mail.dart';
import 'mail_thread.dart';
import 'mail_write.dart';
import 'match.dart';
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
  if (path == '/admin/jobs/new' || path == '/admin/requests/new') return NewJobPage(leadId: q['lead'], customerId: q['customer'], name: q['name'] ?? '', email: q['email'] ?? '', start: q);
  if (p.length == 3 && (p[1] == 'jobs' || p[1] == 'requests')) return JobPage(id: p[2], pay: q['pay'] == '1');
  // An order opens its job; orders made without a request keep their own page.
  if (p.length == 3 && p[1] == 'orders') return OrderToJob(id: p[2], fallback: () => OrderDetailScreen(id: p[2]));
  if (path == '/admin/scan') return HandOverPage(code: q['code'], job: q['job']);
  if (path == '/admin/approvals') return const ApprovalsPage();
  if (path == '/admin/customers') return const CustomersPage();
  if (path == '/admin/customers/new') return const NewCustomerPage();
  // Feedback moved here from the old marketing page on 28 Dec 2026.
  if (path == '/admin/customers/feedback' || path == '/admin/marketing/testimonials') return const FeedbackPage();
  if (p.length == 3 && p[1] == 'customers') return CustomerPage(id: p[2]);
  if (path == '/admin/mail') return q['box'] == null ? const MailPage() : MailListPage(scope: 'company', box: q['box']!);
  if (path == '/admin/mail/new') return ComposePage(box: q['box'], to: q['to'] ?? '', scope: q['scope'] ?? '', draft: q['draft']);
  if (p.length == 3 && p[1] == 'mail' && mailTitles.containsKey(p[2])) {
    return MailListPage(scope: p[2], box: q['box'] ?? 'all', view: q['view'] ?? 'inbox', q: q['q'] ?? '');
  }
  if (p.length == 4 && p[1] == 'mail') return MailThreadPage(box: p[2], id: p[3]);
  if (path == '/admin/money') return const MoneyPage();
  if (path == '/admin/money/cash') return const CashCountPage();
  if (path == '/admin/money/where') return const WhereMoneyIsPage();
  if (path == '/admin/money/transactions') return const TransactionsPage();
  if (path == '/admin/money/refund') return RefundPage(payment: q['payment'] ?? '');
  if (path == '/admin/money/send') return SendMoneyPage(again: q['again'] ?? '');
  if (path == '/admin/money/send/setup') return const SendSetupPage();
  if (p.length == 4 && p[1] == 'money' && p[2] == 'account') return AccountPage(id: p[3]);
  if (p.length == 4 && p[1] == 'money' && p[2] == 'transfer') return TransferPage(id: p[3]);
  if (path == '/admin/notifications') return const InboxPage();
  if (path == '/admin/pricing') {
    return (q['item'] ?? '').isEmpty ? PricesPage(division: q['division']) : PriceItemPage(id: q['item']!, division: q['division'] ?? '');
  }
  if (path == '/admin/pricing/rules') return const PriceRulesPage();
  if (p.length == 3 && p[1] == 'content') return ContentListPage(type: p[2]);
  if (p.length == 4 && p[1] == 'content') return ContentEditPage(type: p[2], id: p[3]);
  if (path == '/admin/finance') return FinancePage(query: q);
  // Old statement links (finance/reports/page.js redirects the same way).
  if (path == '/admin/finance/reports') return FinancePage(query: {...q, 'view': q['view'] ?? 'pl'});
  if (path == '/admin/finance/invoices') {
    return q['view'] == 'all' || q['view'] == 'debtors'
        ? InvoicesPage(start: q['view'] == 'debtors' ? 'debtors' : 'all', find: q['q'] ?? '')
        : const OwedPage();
  }
  if (path == '/admin/finance/books/month' || (path == '/admin/finance/books' && q['month'] != null)) return BooksPage(query: q);
  if (path == '/admin/finance/books') return ReportsPage(query: q);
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
  if (path == '/admin/settings/company') return const CompanyDetailsPage();
  if (path == '/admin/settings/payments') return const PaymentSettingsPage();
  if (path == '/admin/settings/rules') return const RuleSettingsPage();
  if (settingsLists.any((l) => l.$1 == path)) return SettingsListPage(path: path);
  if (path == '/admin/settings/divisions') return const RequestFormPage();
  if (path == '/admin/settings/pictures') return const SitePicturesPage();
  if (path == '/admin/activity') return const ActivityPage();
  if (path == '/admin/system') return const SystemPage();
  if (path == '/admin/governance') return GovernancePage(tab: q['tab']);
  if (path == '/admin/people') return const PeoplePage();
  if (p.length == 3 && p[1] == 'payroll') return PayRunPage(id: p[2]);
  if (path == '/admin/finance/payments') return const PaystackPage();
  if (path == '/admin/finance/match') return MatchPage(query: q);
  if (path == '/admin/finance/ledger') return const LedgerPage();
  if (path == '/admin/finance/expenses/new' || (path == '/admin/finance/expenses' && q['new'] == '1')) return const AddExpensePage();
  if (path == '/admin/finance/expenses') return const ExpensesPage();
  if (p.length == 4 && p[2] == 'invoices') return InvoicePage(id: p[3], query: q);
  if (path == '/admin/me') return const MyProfilePage();
  if (path == '/admin/me/pay') return const MyPayPage();
  if (path == '/admin/security') return const SecurityPage();
  if (p.length == 4 && p[0] == 'v') return VerifyScreen(kind: p[1], keyRef: p[2], sig: p[3]);
  return PageNotFound(path: path);
}

Widget _slide(BuildContext context, Animation<double> a, Animation<double> over, Widget child, {bool tab = false}) {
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
}

Widget _forward(BuildContext context, Animation<double> a, Animation<double> over, Widget child) => _slide(context, a, over, child, tab: true);

/// Going deeper, the new page slides in from the right while the one before it moves a little to the left; going back
/// plays the same the other way. A section of the menu ([tab]) comes forward instead, since it is not deeper.
Route<void> routeFor(String href, {bool tab = false}) => PageRouteBuilder(
      settings: RouteSettings(name: href),
      transitionDuration: Motion.page,
      reverseTransitionDuration: Motion.pageBack,
      pageBuilder: (_, _, _) => _Framed(pageFor(href)),
      transitionsBuilder: tab ? _forward : _slide,
    );

/// A page that has no link of its own, opened inside the admin frame (the second screen of a form).
Route<R> pageRoute<R>(String name, Widget page) => PageRouteBuilder<R>(
      settings: RouteSettings(name: name),
      transitionDuration: Motion.page,
      reverseTransitionDuration: Motion.pageBack,
      pageBuilder: (_, _, _) => _Framed(page),
      transitionsBuilder: _slide,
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
