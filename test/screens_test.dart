import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zulhaco_admin/core/api.dart';
import 'package:zulhaco_admin/core/theme.dart';
import 'package:zulhaco_admin/main.dart';
import 'package:zulhaco_admin/screens/books.dart';
import 'package:zulhaco_admin/screens/inventory.dart';
import 'package:zulhaco_admin/screens/payroll.dart';
import 'package:zulhaco_admin/screens/admin_system.dart';
import 'package:zulhaco_admin/screens/aid.dart';
import 'package:zulhaco_admin/screens/docs.dart';
import 'package:zulhaco_admin/ui/doc_pdf.dart';
import 'package:zulhaco_admin/screens/governance.dart';
import 'package:zulhaco_admin/screens/people.dart';
import 'package:zulhaco_admin/screens/records.dart';
import 'package:zulhaco_admin/screens/finance.dart';
import 'package:zulhaco_admin/screens/finance_desks.dart';
import 'package:zulhaco_admin/screens/invoices.dart';
import 'package:zulhaco_admin/screens/marketing.dart';
import 'package:zulhaco_admin/screens/me.dart';
import 'package:zulhaco_admin/screens/new_request.dart';
import 'package:zulhaco_admin/screens/scan.dart';
import 'package:zulhaco_admin/screens/order_detail.dart';
import 'package:zulhaco_admin/screens/request_detail.dart';
import 'package:zulhaco_admin/screens/router.dart';
import 'package:zulhaco_admin/screens/shell.dart';
import 'package:zulhaco_admin/screens/content.dart';
import 'package:zulhaco_admin/screens/hub.dart';
import 'package:zulhaco_admin/screens/reports.dart';
import 'package:zulhaco_admin/screens/targets.dart';
import 'package:zulhaco_admin/screens/sign_in.dart';
import 'package:zulhaco_admin/screens/work.dart';
import 'package:zulhaco_admin/screens/tasks.dart';
import 'package:zulhaco_admin/ui/kit.dart';

import 'finance_fixtures.dart';

/// Fake website answers shaped like the real /api/app/* routes, to catch layout errors on a phone-sized screen.
final _data = <String, Object>{
  '/api/admin/inbox': {'unread': 2, 'items': []},
  '/api/app/today': {
    'tiles': [
      {'key': 'new', 'label': 'New requests', 'value': 3, 'tab': 'requests', 'tone': 'info'},
      {'key': 'unpaid', 'label': 'Unpaid invoices', 'value': 1250000, 'money': true},
      {'key': 'overdue', 'label': 'Past due date', 'value': 1, 'tab': 'orders', 'tone': 'danger'},
    ],
    'needsReply': [
      {'id': 'r1', 'ref': 'ZP-0001', 'name': 'Amina Bello', 'divisionLabel': 'Zulhaco Prints', 'service': 'Flex banner', 'status': 'new', 'createdMs': 1}
    ],
    'myTasks': [
      {'id': 't1', 'title': 'Call the printer about stock', 'status': 'todo', 'dueDate': '2026-12-21'}
    ],
  },
  '/api/app/home': {
    'hello': 'Good morning, Ada',
    'date': 'Sunday, 20 December',
    'canCreate': true,
    'lenses': [
      {'id': 'group', 'label': 'Group'},
      {'id': 'prints', 'label': 'Prints'}
    ],
    'current': 'group',
    'figuresTitle': 'Jobs and orders',
    'attention': [
      {'label': 'Requests past the response target', 'n': 2, 'href': '/admin/requests?status=new'},
      {'label': 'Quotes awaiting approval', 'n': 0, 'href': '/admin/approvals'}
    ],
    'notes': [],
    'figures': [
      {'label': 'New requests', 'value': 3, 'text': '3', 'icon': 'list', 'href': '/admin/requests?status=new'},
      {'label': 'Income, 30 days', 'value': 1250000, 'text': '₦1,250,000', 'icon': 'coins', 'tone': 'success'},
      {'label': 'Overdue orders', 'value': 1, 'text': '1', 'icon': 'clock', 'tone': 'danger', 'href': '/admin/orders'}
    ],
    'menu': [
      {'href': '/admin/requests', 'label': 'Requests', 'icon': 'list'},
      {'href': '/admin/finance', 'label': 'Money', 'icon': 'wallet'}
    ],
    'panels': [
      {
        'title': 'Open requests by division',
        'body': {'kind': 'list', 'rows': [{'label': 'Zulhaco Prints', 'value': 4}]}
      },
      {
        'title': 'Due soon',
        'action': {'label': 'All orders', 'href': '/admin/orders'},
        'body': {
          'kind': 'rows',
          'rows': [
            {'ref': 'ZP-0002', 'href': '/admin/orders/o1', 'text': 'Kano Traders Ltd', 'right': {'text': '2d overdue', 'tone': 'danger'}}
          ]
        }
      }
    ],
  },
  '/api/app/requests': {
    'items': [
      {'id': 'r1', 'ref': 'ZP-0001', 'name': 'Amina Bello', 'phone': '08030000000', 'division': 'prints', 'divisionLabel': 'Zulhaco Prints',
       'serviceTitle': 'Flex banner', 'status': 'new', 'createdMs': 1, 'source': 'walk-in', 'waiting': 75, 'target': 60, 'warn': 30}
    ],
    'leads': [{'id': 'l1', 'name': 'Musa', 'phone': '08030000000', 'need': 'Business cards', 'division': 'prints', 'contactBy': 'whatsapp', 'createdMs': 1}],
    'canCreate': true,
    'sources': [{'value': '', 'label': 'All sources'}, {'value': 'walk-in', 'label': 'Walk-in'}],
    'sourceLabels': {'walk-in': 'Walk-in'},
    'statuses': [{'value': 'new', 'label': 'New'}, {'value': 'contacted', 'label': 'Contacted'}],
    'divisions': [{'value': 'prints', 'label': 'Zulhaco Prints'}],
    'divisionNames': {'prints': 'Zulhaco Prints'},
  },
  '/api/app/leads': {'items': [{'id': 'l1', 'name': 'Musa', 'phone': '08030000000', 'need': 'Business cards', 'division': 'prints', 'contactBy': 'whatsapp', 'createdMs': 1}]},
  '/api/app/orders': {
    'items': [
      {'id': 'o1', 'ref': 'ZP-0002', 'name': 'Kano Traders Ltd', 'divisionLabel': 'Zulhaco Prints', 'status': 'in_production', 'total': 450000, 'paid': 315000, 'dueDate': '2026-12-01'}
    ]
  },
  '/api/app/requests/r1': {
    'id': 'r1', 'ref': 'ZP-0001', 'name': 'Amina Bello', 'phone': '08030000000', 'email': 'a@example.com', 'divisionLabel': 'Zulhaco Prints',
    'service': 'Flex banner', 'status': 'new', 'createdMs': 1, 'source': 'walk-in', 'assignedName': '',
    'answers': [{'label': 'Size', 'value': '6 ft x 3 ft'}],
    'history': [{'at': 1, 'by': 'Website', 'to': 'new', 'note': ''}],
    'messages': [{'at': 1, 'from': 'staff', 'by': 'Ada', 'text': 'Hello', 'internal': true}],
    'canEdit': true,
    'statusOptions': [{'value': 'new', 'label': 'New'}, {'value': 'contacted', 'label': 'Contacted'}],
    'details': [{'label': 'Size', 'value': '6 ft x 3 ft'}],
    'files': [{'id': 'f1', 'name': 'proof.pdf', 'status': 'clean', 'tone': 'success', 'source': 'staff', 'shared': true}],
    'staffList': [{'uid': 'u1', 'name': 'Ada'}],
    'quotesShown': true,
    'canCreateQuote': true,
    'tierLimit': 500000,
    'quotes': [
      {'id': 'q1', 'version': 1, 'total': 90000, 'status': 'pending_approval', 'statusLabel': 'Awaiting approval', 'tone': 'warning',
       'createdByName': 'Ada', 'approvals': [], 'overrideNeed': 'none', 'items': [{'description': 'Banner', 'qty': 1, 'unitPrice': 90000}]}
    ],
    'priceList': [{'id': 'p1', 'name': 'Flex banner', 'unit': 'sq ft', 'minQty': 1, 'options': []}],
  },
  '/api/app/requests/j1': {
    'id': 'j1', 'ref': 'ZP-0009', 'name': 'Amina Bello', 'phone': '08030000000', 'email': 'a@example.com', 'divisionLabel': 'Zulhaco Prints',
    'service': 'Flex banner', 'status': 'converted', 'createdMs': 1, 'assignedTo': 'u1',
    'details': [{'label': 'Size', 'value': '6 ft x 3 ft'}, {'label': 'Delivery', 'value': 'Collection'}],
    'files': [], 'messages': [], 'history': [], 'canEdit': true, 'staffList': [{'uid': 'u1', 'name': 'Ada'}],
    'statusOptions': [{'value': 'converted', 'label': 'Converted'}], 'quotes': [], 'canCreateQuote': false,
    'job': {
      'step': 'ready', 'index': 5, 'stopped': false, 'held': false,
      'steps': ['Request', 'Quote', 'Payment', 'Design', 'In production', 'Ready', 'Done'],
      'badge': {'label': 'Ready', 'tone': 'info'}, 'team': 'Sales: Ada · Production: Bayo',
      'owed': 22500, 'proofs': 1,
      'can': {'quote': false, 'produce': true, 'chat': true, 'assign': true, 'pay': false, 'director': false},
      'order': {'id': 'o9', 'status': 'ready', 'debt': false, 'closedHow': null}, 'invoice': null, 'showQuotes': false,
      'orderPage': {'id': 'o9', 'total': 90000, 'paid': 67500, 'payments': [], 'invoicesShown': false, 'canEdit': false},
      'history': [{'at': 1, 'by': 'Bayo', 'label': 'Ready', 'note': ''}],
      'startTab': 'details',
    },
  },
  '/api/app/orders/o1': {
    'id': 'o1', 'ref': 'ZP-0002', 'name': 'Kano Traders Ltd', 'phone': '08030000000', 'divisionLabel': 'Zulhaco Prints',
    'status': 'in_production', 'total': 450000, 'paid': 315000, 'dueDate': '2026-12-01', 'createdMs': 1,
    'history': [{'at': 1, 'by': 'Ada', 'to': 'confirmed'}], 'canEdit': true,
    'progress': [{'id': 'confirmed', 'label': 'Confirmed'}, {'id': 'in_production', 'label': 'In production'}, {'id': 'ready', 'label': 'Ready'}],
    'payments': [{'at': 1, 'amount': 315000, 'method': 'transfer', 'reference': 'TRF1', 'recordedBy': 'Ada'}],
    'invoicesShown': true,
    'invoices': [{'id': 'i1', 'number': 'INV-1', 'kind': 'deposit', 'total': 315000, 'paid': 315000, 'credited': 0, 'status': 'paid', 'statusLabel': 'Paid', 'tone': 'success', 'open': 0}],
    'defaults': {'depositPercent': 70, 'vatRate': 7.5},
    'statusOptions': [{'value': 'in_production', 'label': 'In production'}, {'value': 'ready', 'label': 'Ready'}],
  },
  '/api/app/tasks': {
    'items': [
      {
        'id': 't1', 'title': 'Call the printer about stock', 'description': '', 'division': 'prints', 'assignedTo': 'me',
        'assignedName': 'Ada Lovelace', 'dueDate': '2026-12-01', 'priority': 'high', 'status': 'todo',
        'checklist': [{'id': 'c1', 'text': 'Ask for prices', 'done': true}, {'id': 'c2', 'text': 'Book', 'done': false}],
        'mine': true, 'overdue': true, 'progress': '1/2', 'subtitle': 'Ada Lovelace · due 2026-12-01 · 1/2',
        'badge': {'tone': 'danger', 'text': 'Overdue'}, 'statusLabel': 'To do', 'statusTone': 'neutral', 'canEdit': true,
      },
      {
        'id': 't2', 'title': 'Send proof for letterheads', 'division': 'prints', 'assignedTo': 'u2', 'assignedName': 'Musa',
        'dueDate': '', 'priority': 'normal', 'status': 'doing', 'checklist': [], 'mine': false, 'overdue': false,
        'subtitle': 'Musa', 'badge': null, 'statusLabel': 'In progress', 'statusTone': 'primary', 'canEdit': true,
      },
    ],
    'staff': [{'uid': 'me', 'name': 'Ada Lovelace', 'divs': ['prints']}, {'uid': 'u2', 'name': 'Musa', 'divs': ['prints']}],
    'divisions': [{'slug': 'prints', 'name': 'Zulhaco Prints'}, {'slug': 'group', 'name': 'Group (general)'}],
    'me': 'me',
    'canAssign': true,
    'assignDivisions': ['prints'],
    'canViewAll': true,
    'columns': [{'id': 'todo', 'label': 'To do'}, {'id': 'doing', 'label': 'In progress'}, {'id': 'done', 'label': 'Done'}],
    'priorities': [{'value': 'low', 'label': 'Low'}, {'value': 'normal', 'label': 'Normal'}, {'value': 'high', 'label': 'High'}],
  },
  '/api/app/requests/new': {
    'divisions': [{'slug': 'prints', 'name': 'Zulhaco Prints'}],
    'services': [{'slug': 'banners', 'title': 'Flex banners', 'division': 'prints'}],
    'lead': {'id': 'l1', 'name': 'Kabir Sani', 'phone': '08030000000', 'need': '500 flyers', 'division': 'prints'},
    'sources': [{'value': 'walk-in', 'label': 'Walk-in'}, {'value': 'website', 'label': 'Website call-back'}],
  },
  '/api/app/me/profile': {
    'me': {'name': 'Ada Lovelace', 'email': 'ada@zulhaco.test', 'title': '', 'roles': ['Sales and Support'], 'photo': null, 'uploaded': false},
    'profile': {'phone': '0803', 'emergencyName': '', 'emergencyPhone': '', 'employmentType': 'Full time', 'employmentDateLabel': ''},
    'managerName': 'Musa',
  },
  '/api/app/me/pay': {
    'totals': {'ytd': 15000000, 'total': 15000000, 'count': 2},
    'slips': [
      {'id': 'p1', 'label': 'November 2026', 'month': '2026-11', 'status': 'paid', 'gross': 16000000, 'deductions': 1000000, 'net': 15000000, 'paidOn': '30 Nov 2026', 'badge': {'tone': 'success', 'text': 'Paid 30 Nov 2026'}},
    ],
  },
  '/api/app/security': {'enabled': true, 'recoveryLeft': 7, 'enrolledOn': '01/12/2026', 'policy': true, 'forced': false},
  '/api/app/approvals': {'items': [{'id': 'V6lSCVIZBAmJiKKUGpGO', 'ref': 'ZG-AP-2026-0001', 'requestId': 'YLKB219vf7Zc1t6bNvlq', 'canOpen': false, 'divisionLabel': 'Apparel', 'line': 'Version 1 by Test CEO · 20 Dec 2026, 15:15 · 0 of 1 approvals', 'total': '₦260,000', 'items': [{'description': 'Polo shirt with logo', 'qty': 40, 'amount': '₦260,000'}], 'notes': 'Test quote', 'override': null, 'ok': true, 'completes': true, 'reason': ''}]},
  '/api/app/customers': {'items': [{'id': 'phone:2348000000115', 'name': 'Fatima Yusuf (test)', 'organisation': '', 'email': '–', 'phone': '+234 800 000 0115', 'city': 'Kano', 'lastRequest': '20 Dec 2026, 15:15'}, {'id': 'emeka@zulhaco.test', 'name': 'Emeka Obi (test)', 'organisation': '', 'email': 'emeka@zulhaco.test', 'phone': '+234 800 000 0114', 'city': 'Kano', 'lastRequest': '20 Dec 2026, 15:15'}]},
  '/api/app/pricing': {'items': [{'id': 'lhElHg0yP7dnvg1dMe7n', 'name': 'Branded jotter (A5)', 'division': 'prints', 'category': 'Printed materials', 'unit': 'pcs', 'materialPerUnit': 1200, 'labourPerUnit': 150, 'setupCost': 5000, 'overheadPct': null, 'profitPct': null, 'marketPerUnit': 2500, 'minQty': 50, 'options': [{'label': 'Gold foil logo', 'costPerUnit': 200}], 'notes': '', 'active': true, 'updatedBy': 'Test Prints Head', 'row': {'subtitle': 'Printed materials · cost ₦1,350 per pcs · profit 30%', 'total': '₦200,500', 'forQty': 'for 100 pcs'}, 'sampleQty': 100}], 'divisions': [{'slug': 'prints', 'name': 'Prints'}], 'editDivisions': ['prints'], 'canRules': true, 'rulesForm': {'overheadPct': '10', 'profitPct': '30', 'floorPct': '25', 'marketFlagPct': '15', 'minMarginPct': '', 'roundTotalTo': '500', 'urgentPct': '20', 'designMin': '5000', 'quoteValidDays': '7', 'depositPct': '70', 'fullUpfrontUnder': '50000', 'tiers': [{'under': '1000', 'step': '10'}, {'under': '10000', 'step': '50'}, {'under': '', 'step': '100'}]}, 'ruleFields': [{'key': 'overheadPct', 'label': 'Overheads (%)', 'hint': 'Added on top of the job cost for rent, power and data.'}, {'key': 'profitPct', 'label': 'Profit (%)', 'hint': 'Added on top of cost plus overheads.'}, {'key': 'floorPct', 'label': 'Lowest price: job cost plus (%)', 'hint': 'Either director may lower a price down to this. Below it needs both directors and a reason.'}, {'key': 'marketFlagPct', 'label': 'Warn when above market by (%)', 'hint': 'The price is flagged, never cut automatically.'}, {'key': 'minMarginPct', 'label': 'Warn when profit is below (% of price)', 'hint': 'Leave empty for no warning.'}, {'key': 'roundTotalTo', 'label': 'Round the job total up to (₦)', 'hint': '0 rounds the unit price by the steps below instead.'}, {'key': 'urgentPct', 'label': 'Urgent jobs, under 48 hours (+%)', 'hint': ''}, {'key': 'designMin', 'label': 'Smallest design fee (₦)', 'hint': 'Design is always its own line.'}, {'key': 'quoteValidDays', 'label': 'Quotes are valid for (days)', 'hint': ''}, {'key': 'depositPct', 'label': 'Deposit before any supplier is paid (%)', 'hint': ''}, {'key': 'fullUpfrontUnder', 'label': 'Paid in full first when the job is under (₦)', 'hint': ''}], 'defaults': {'overheadPct': 10, 'profitPct': 30}},
  '/api/app/price': {'price': {'qty': 100, 'perUnitCost': 1350, 'breakdown': {'materials': 120000, 'labour': 15000, 'options': 0, 'setup': 5000, 'overheads': 14000, 'urgent': 0}, 'direct': 140000, 'overheadPct': 10, 'profitPct': 30, 'cost': 154000, 'unitPrice': 2005, 'total': 200500, 'floor': 175000, 'floorUnit': 1750, 'designFee': 0, 'jobTotal': 200500, 'deposit': 140350, 'urgent': false, 'profit': 46500, 'marginPct': 23.19, 'market': 250000, 'vsMarketPct': -19.8, 'optionLabels': [], 'warnings': []}, 'view': {'rows': [{'label': 'Materials', 'value': '₦120,000'}, {'label': 'Labour', 'value': '₦15,000'}, {'label': 'Setup', 'value': '₦5,000'}, {'label': 'Overheads', 'value': '₦14,000'}], 'cost': '₦154,000', 'profitLabel': 'Profit (23.19% of the price)', 'profit': '₦46,500', 'each': '₦2,005 each × 100', 'total': '₦200,500', 'design': null, 'floor': 'Lowest price: ₦175,000 (₦1,750 each). Only a director may go lower than the list price, and only both directors, with a reason, below this.', 'deposit': 'Deposit before any supplier is paid: ₦140,350 of ₦200,500.', 'market': 'Market price for this quantity: ₦250,000 (-19.8%)', 'warnings': []}, 'lines': [{'description': 'Branded jotter (A5)', 'qty': 100, 'unitPrice': 2005, 'listUnitPrice': 2005, 'floorUnitPrice': 1750}]},
  '/api/app/content/services': {'label': 'Services', 'hasDivision': true, 'rows': [{'id': 'EC3cHsUrS28MCxutO018', 'title': 'Flex banners', 'division': 'Zulhaco Prints', 'published': false}]},
  '/api/app/content/services/EC3cHsUrS28MCxutO018': {'label': 'Services', 'fields': [{'key': 'title', 'label': 'Title', 'type': 'text', 'required': true}, {'key': 'division', 'label': 'Division', 'type': 'division', 'required': true}, {'key': 'slug', 'label': 'URL slug (auto if empty)', 'type': 'text'}, {'key': 'summary', 'label': 'Short summary', 'type': 'textarea'}, {'key': 'body', 'label': 'Full description', 'type': 'textarea', 'rows': 8}, {'key': 'images', 'label': 'Images', 'type': 'images'}, {'key': 'order', 'label': 'Display order (small first)', 'type': 'number'}, {'key': 'published', 'label': 'Published', 'type': 'checkbox'}], 'initial': {'id': 'EC3cHsUrS28MCxutO018', 'title': 'Flex banners', 'division': 'prints', 'slug': 'flex-banners', 'summary': 'Large banners for events', 'body': '', 'images': [], 'order': 1, 'published': false, 'createdBy': 'uayt9wif31z', 'date': ''}, 'canPublish': true, 'divisionOptions': [{'value': 'prints', 'label': 'Zulhaco Prints'}, {'value': 'multimedia', 'label': 'Zulhaco Multimedia'}, {'value': 'apparel', 'label': 'Zulhaco Apparel'}, {'value': 'aid', 'label': 'Zulhaco Aid'}, {'value': 'group', 'label': 'Group (general)'}]},
  '/api/app/targets': {'month': '2026-12', 'months': [{'value': '2026-12', 'label': 'December 2026'}, {'value': '2026-11', 'label': 'November 2026'}, {'value': '2026-10', 'label': 'October 2026'}, {'value': '2026-09', 'label': 'September 2026'}, {'value': '2026-08', 'label': 'August 2026'}, {'value': '2026-07', 'label': 'July 2026'}], 'cards': [{'slug': 'prints', 'name': 'Zulhaco Prints', 'actuals': {'requests': 5, 'orders': 3, 'revenue': 22500, 'responseMinutes': 0, 'quoteAcceptRate': 100}, 'targets': {}, 'rows': [{'key': 'requests', 'label': 'New requests', 'value': '5 · no target', 'target': null, 'progress': null, 'done': false}, {'key': 'orders', 'label': 'Orders created', 'value': '3 · no target', 'target': null, 'progress': null, 'done': false}, {'key': 'revenue', 'label': 'Revenue collected', 'value': '₦22,500 · no target', 'target': null, 'progress': null, 'done': false}, {'key': 'responseMinutes', 'label': 'Average first response (minutes)', 'value': '0 · no target', 'target': null, 'progress': null, 'done': false}, {'key': 'quoteAcceptRate', 'label': 'Quotes accepted (%)', 'value': '100 · no target', 'target': null, 'progress': null, 'done': false}]}], 'canManage': true, 'metrics': [{'key': 'requests', 'label': 'New requests'}, {'key': 'orders', 'label': 'Orders created'}, {'key': 'revenue', 'label': 'Revenue collected'}, {'key': 'responseMinutes', 'label': 'Average first response (minutes)'}, {'key': 'quoteAcceptRate', 'label': 'Quotes accepted (%)'}]},
  '/api/app/reports': {'sections': [{'slug': 'prints', 'name': 'Zulhaco Prints', 'months': [{'month': '2026-12', 'label': 'December 2026', 'status': 'Not started', 'tone': 'neutral'}, {'month': '2026-11', 'label': 'November 2026', 'status': 'Not started', 'tone': 'neutral'}, {'month': '2026-10', 'label': 'October 2026', 'status': 'Not started', 'tone': 'neutral'}, {'month': '2026-09', 'label': 'September 2026', 'status': 'Not started', 'tone': 'neutral'}, {'month': '2026-08', 'label': 'August 2026', 'status': 'Not started', 'tone': 'neutral'}, {'month': '2026-07', 'label': 'July 2026', 'status': 'Not started', 'tone': 'neutral'}]}]},
  '/api/app/reports/prints/2026-12': {'division': 'prints', 'month': '2026-12', 'title': 'Zulhaco Prints: December 2026', 'status': null, 'statusLabel': 'Not started', 'statusTone': 'neutral', 'note': 'Numbers are live until the report is submitted.', 'sheet': {'world': 'prints', 'type': 'report', 'name': 'Zulhaco Prints', 'stamp': null, 'title': 'Monthly report', 'titleSize': 'long', 'number': null, 'subtitle': 'December 2026 · Draft, numbers live', 'panel': [['Division', 'Zulhaco Prints'], ['Month', 'December 2026'], ['Status', 'Draft'], ['Numbers', 'Live']], 'to': {'label': 'For', 'lines': ['CEO', 'Directors']}, 'boxes': [['New requests', '5'], ['Orders created', '3']], 'side': null, 'qr': {'url': 'http://localhost:3000/admin/reports/prints/2026-12', 'caption': 'Scan to open this report (staff sign-in)'}, 'thanks': 'Division monthly report', 'terms': 'For internal use. Numbers stay live until the division submits the report.', 'contact': {'email': 'zulhacogroup@gmail.com', 'phones': ['09061753717', '07036030662'], 'address': 'A05 Clara Street, Rafin Guza, Kaduna'}, 'company': 'Zulhaco Horizon Ltd · RC 7960361', 'footLine': 'Zulhaco Prints is a division of Zulhaco Horizon Ltd · RC 7960361', 'fileName': 'Zulhaco-Prints_Monthly-report_December-2026.pdf'}, 'table': {'columns': ['Measure', 'Result', 'Target', 'Progress'], 'rows': [['New requests', '5', 'No target', '–'], ['Orders created', '3', 'No target', '–'], ['Revenue collected', '₦22,500', 'No target', '–'], ['Average first response (minutes)', '0', 'No target', '–'], ['Quotes accepted (%)', '100', 'No target', '–']]}, 'comment': '', 'reviewComment': '', 'canSubmit': true, 'canReview': false},
  '/api/app/marketing/overview': {'stats': [{'key': 'requests', 'label': 'Requests, last 30 days', 'value': 0, 'icon': 'list'}, {'key': 'tracked', 'label': 'From a tracked source', 'value': 0, 'icon': 'megaphone', 'hint': 'Not “direct”'}, {'key': 'feedback', 'label': 'Feedback waiting', 'value': 2, 'icon': 'star', 'tone': 'warning'}, {'key': 'seo', 'label': 'SEO issues', 'value': 2, 'icon': 'search', 'tone': 'warning', 'hint': '1 posts published this month'}], 'sources': [], 'campaigns': [{'id': 'eid-flyers-2026', 'name': 'Eid flyers 2026', 'channel': 'Flyer or print', 'requests': 0, 'won': 0, 'value': 0, 'valueText': '₦0'}, {'id': 'ig-reels', 'name': 'Instagram reels', 'channel': 'Instagram', 'requests': 0, 'won': 0, 'value': 0, 'valueText': '₦0'}], 'tabs': [{'id': 'overview', 'label': 'Overview', 'href': '/admin/marketing'}, {'id': 'campaigns', 'label': 'Campaigns', 'href': '/admin/marketing/campaigns'}, {'id': 'testimonials', 'label': 'Feedback', 'href': '/admin/marketing/testimonials'}, {'id': 'calendar', 'label': 'Content calendar', 'href': '/admin/marketing/calendar'}, {'id': 'seo', 'label': 'SEO health', 'href': '/admin/marketing/seo'}, {'id': 'broadcasts', 'label': 'Broadcasts', 'href': '/admin/marketing/broadcasts'}]},
  '/api/app/marketing/campaigns': {'campaigns': [{'code': 'eid-flyers-2026', 'name': 'Eid flyers 2026', 'division': 'prints', 'channel': 'Flyer or print', 'startsAt': '2026-12-05', 'endsAt': '2026-12-28', 'notes': '', 'active': true, 'requests': 0, 'won': 0, 'value': 0, 'valueText': '₦0', 'link': 'http://localhost:3000/?c=eid-flyers-2026&utm_source=flyer-or-print&utm_campaign=eid-flyers-2026', 'flyer': 'http://localhost:3000/?c=eid-flyers-2026&utm_source=flyer&utm_medium=print&utm_campaign=eid-flyers-2026'}, {'code': 'ig-reels', 'name': 'Instagram reels', 'division': 'group', 'channel': 'Instagram', 'startsAt': '2026-11-01', 'endsAt': '2026-11-30', 'notes': '', 'active': false, 'requests': 0, 'won': 0, 'value': 0, 'valueText': '₦0', 'link': 'http://localhost:3000/?c=ig-reels&utm_source=instagram&utm_campaign=ig-reels', 'flyer': 'http://localhost:3000/?c=ig-reels&utm_source=flyer&utm_medium=print&utm_campaign=ig-reels'}], 'divisions': [{'slug': 'prints', 'name': 'Zulhaco Prints'}, {'slug': 'multimedia', 'name': 'Zulhaco Multimedia'}, {'slug': 'apparel', 'name': 'Zulhaco Apparel'}, {'slug': 'aid', 'name': 'Zulhaco Aid'}], 'canEdit': true, 'tabs': [{'id': 'overview', 'label': 'Overview', 'href': '/admin/marketing'}, {'id': 'campaigns', 'label': 'Campaigns', 'href': '/admin/marketing/campaigns'}, {'id': 'testimonials', 'label': 'Feedback', 'href': '/admin/marketing/testimonials'}, {'id': 'calendar', 'label': 'Content calendar', 'href': '/admin/marketing/calendar'}, {'id': 'seo', 'label': 'SEO health', 'href': '/admin/marketing/seo'}, {'id': 'broadcasts', 'label': 'Broadcasts', 'href': '/admin/marketing/broadcasts'}]},
  '/api/app/marketing/testimonials': {'items': [{'id': 't3', 'ref': 'ZP-2612-003', 'division': 'prints', 'rating': 3, 'text': 'The banners came out sharp and were ready on time. Will order again.', 'name': 'Aisha B.', 'status': 'approved'}, {'id': 't2', 'ref': 'ZP-2612-002', 'division': 'prints', 'rating': 4, 'text': 'The banners came out sharp and were ready on time. Will order again.', 'name': 'Aisha B.', 'status': 'pending'}, {'id': 't1', 'ref': 'ZP-2612-001', 'division': 'prints', 'rating': 5, 'text': 'The banners came out sharp and were ready on time. Will order again.', 'name': 'Aisha B.', 'status': 'pending'}], 'canEdit': true, 'divisionNames': {'prints': 'Zulhaco Prints', 'multimedia': 'Zulhaco Multimedia', 'apparel': 'Zulhaco Apparel', 'aid': 'Zulhaco Aid'}, 'tabs': [{'id': 'overview', 'label': 'Overview', 'href': '/admin/marketing'}, {'id': 'campaigns', 'label': 'Campaigns', 'href': '/admin/marketing/campaigns'}, {'id': 'testimonials', 'label': 'Feedback', 'href': '/admin/marketing/testimonials'}, {'id': 'calendar', 'label': 'Content calendar', 'href': '/admin/marketing/calendar'}, {'id': 'seo', 'label': 'SEO health', 'href': '/admin/marketing/seo'}, {'id': 'broadcasts', 'label': 'Broadcasts', 'href': '/admin/marketing/broadcasts'}]},
  '/api/app/marketing/calendar': {'items': [{'id': 'pp1', 'kind': 'post', 'date': '2026-12-10', 'label': 'How to prepare print files', 'href': '/admin/content/posts/p1', 'tone': 'success', 'badge': 'Published'}, {'id': 'ceid-flyers-2026starts', 'kind': 'campaign', 'date': '2026-12-05', 'label': 'Eid flyers 2026 starts', 'href': '/admin/marketing/campaigns', 'tone': 'info', 'badge': 'Campaign'}, {'id': 'ceid-flyers-2026ends', 'kind': 'campaign', 'date': '2026-12-28', 'label': 'Eid flyers 2026 ends', 'href': '/admin/marketing/campaigns', 'tone': 'info', 'badge': 'Campaign'}, {'id': 'cig-reelsstarts', 'kind': 'campaign', 'date': '2026-11-01', 'label': 'Instagram reels starts', 'href': '/admin/marketing/campaigns', 'tone': 'info', 'badge': 'Campaign'}, {'id': 'cig-reelsends', 'kind': 'campaign', 'date': '2026-11-30', 'label': 'Instagram reels ends', 'href': '/admin/marketing/campaigns', 'tone': 'info', 'badge': 'Campaign'}], 'tabs': [{'id': 'overview', 'label': 'Overview', 'href': '/admin/marketing'}, {'id': 'campaigns', 'label': 'Campaigns', 'href': '/admin/marketing/campaigns'}, {'id': 'testimonials', 'label': 'Feedback', 'href': '/admin/marketing/testimonials'}, {'id': 'calendar', 'label': 'Content calendar', 'href': '/admin/marketing/calendar'}, {'id': 'seo', 'label': 'SEO health', 'href': '/admin/marketing/seo'}, {'id': 'broadcasts', 'label': 'Broadcasts', 'href': '/admin/marketing/broadcasts'}]},
  '/api/app/marketing/seo': {'issues': [{'type': 'posts', 'id': 'p1', 'title': 'How to prepare print files', 'issue': 'Excerpt is missing or too short', 'label': 'Insight', 'href': '/admin/content/posts/p1'}, {'type': 'posts', 'id': 'p1', 'title': 'How to prepare print files', 'issue': 'No cover image', 'label': 'Insight', 'href': '/admin/content/posts/p1'}], 'tabs': [{'id': 'overview', 'label': 'Overview', 'href': '/admin/marketing'}, {'id': 'campaigns', 'label': 'Campaigns', 'href': '/admin/marketing/campaigns'}, {'id': 'testimonials', 'label': 'Feedback', 'href': '/admin/marketing/testimonials'}, {'id': 'calendar', 'label': 'Content calendar', 'href': '/admin/marketing/calendar'}, {'id': 'seo', 'label': 'SEO health', 'href': '/admin/marketing/seo'}, {'id': 'broadcasts', 'label': 'Broadcasts', 'href': '/admin/marketing/broadcasts'}]},
  '/api/app/marketing/broadcasts': {'audience': 0, 'items': [{'id': 'bVNobgHOGAx6IisZvApR', 'subject': 'New year printing offer', 'body': 'Hello all, our new year offer is here.', 'status': 'draft', 'sent': 0, 'total': 0, 'sentAt': null}], 'tabs': [{'id': 'overview', 'label': 'Overview', 'href': '/admin/marketing'}, {'id': 'campaigns', 'label': 'Campaigns', 'href': '/admin/marketing/campaigns'}, {'id': 'testimonials', 'label': 'Feedback', 'href': '/admin/marketing/testimonials'}, {'id': 'calendar', 'label': 'Content calendar', 'href': '/admin/marketing/calendar'}, {'id': 'seo', 'label': 'SEO health', 'href': '/admin/marketing/seo'}, {'id': 'broadcasts', 'label': 'Broadcasts', 'href': '/admin/marketing/broadcasts'}]},
  '/api/app/verify': {
    'ok': true, 'paper': false, 'title': 'Collection code for ZG-PR-2026-0004', 'sub': "Check the client's name, then confirm the handover.",
    'rows': [['Client', 'Musa Danjuma'], ['Balance', '₦22,500']],
    'collect': {'id': 'o1', 'state': 'ready', 'owed': '₦22,500'},
  },
};

final _posts = <(String, dynamic)>[];

Api _api() {
  final api = Api(client: MockClient((r) async {
    if (r.method == 'POST') _posts.add((r.url.path, jsonDecode(r.body)));
    return http.Response.bytes(utf8.encode(jsonEncode(_data[r.url.path] ?? recordsData['${r.url.path}?tab=${r.url.queryParameters['tab']}'] ?? financeData[r.url.path] ?? inventoryData[r.url.path] ?? payrollData[r.url.path] ?? peopleData[r.url.path] ?? governanceData[r.url.path] ?? aidData[r.url.path] ?? systemData[r.url.path] ?? docData[r.url.path] ?? {})), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }));
  api.state = AuthState.signedIn;
  api.me = {
    'name': 'Ada Lovelace',
    'can': {'requests:view': true, 'requests:create': true, 'orders:view': true, 'tasks:view_own': true},
    'roles': 'Sales and Support',
    'menu': [
      {'href': '/admin/requests', 'label': 'Requests', 'icon': 'list', 'section': 'Work', 'hub': 'work'},
      {'href': '/admin/orders', 'label': 'Orders', 'icon': 'box', 'section': 'Work', 'hub': 'work'},
      {'href': '/admin/finance', 'label': 'Money', 'icon': 'wallet', 'section': 'Money', 'hub': 'money'}
    ],
    'hubs': [{'id': 'work', 'label': 'Work'}, {'id': 'money', 'label': 'Money'}],
    'labels': {'request': {'new': 'New'}, 'order': {'in_production': 'In production'}},
  };
  return api;
}

Finder _vertical() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

Future<void> _pump(WidgetTester t, Widget w, {double scale = 1, Brightness b = Brightness.light}) async {
  t.view.physicalSize = const Size(360 * 3, 740 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(ApiScope(
      api: _api(),
      child: MaterialApp(
        theme: buildTheme(b),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Material(child: w),
      )));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('Home shows the website blocks: attention, figures, menu, panels', (t) async {
    await _pump(t, const Shell());
    expect(find.textContaining('Good morning, Ada'), findsOneWidget);
    expect(find.text('Requests past the response target'), findsOneWidget);
    expect(find.text('Quotes awaiting approval'), findsNothing); // zero rows hidden, as on the website
    expect(find.text('New requests'), findsOneWidget);
    expect(find.text('₦1,250,000'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Money'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Money'), findsOneWidget); // menu tile
    await t.scrollUntilVisible(find.textContaining('ZP-0002', findRichText: true), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('2d overdue'), findsOneWidget);
    expect(find.text('Requests'), findsWidgets); // bottom bar
  });

  testWidgets('An unknown admin link opens the not-found page', (t) async {
    await _pump(t, const Shell());
    await t.scrollUntilVisible(find.text('Money'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Money'));
    await t.pumpAndSettle();
    expect(find.text('Overview'), findsWidgets); // Finance is native now
    openHref(t.element(find.text('Overview').first), '/admin/not-a-page');
    await t.pumpAndSettle();
    expect(find.text('Page not found'), findsOneWidget);
  });

  testWidgets('Requests page: hub chips, call-backs, filters, cards, board; profile menu', (t) async {
    await _pump(t, const Shell());
    await t.tap(find.byKey(const ValueKey('tab:/admin/requests')));
    await t.pumpAndSettle();
    expect(find.text('Call-back requests'), findsOneWidget);
    expect(find.text('Record as request'), findsOneWidget);
    await t.scrollUntilVisible(find.text('ZP-0001'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('75 min'), findsOneWidget); // waiting badge
    expect(find.text('Walk-in'), findsOneWidget); // source badge
    await t.enterText(find.byType(TextField).first, 'nobody');
    await t.pumpAndSettle();
    expect(find.text('No requests match'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '');
    await t.tap(find.text('Board'));
    await t.pumpAndSettle();
    expect(find.text('75 min waiting'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tab:/admin/orders')));
    await t.pumpAndSettle();
    expect(find.text('Kano Traders Ltd'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tab:profile')));
    await t.pumpAndSettle();
    expect(find.text('Sales and Support'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('Request and order details render', (t) async {
    await _pump(t, const RequestDetailScreen(id: 'r1'));
    expect(find.text('6 ft x 3 ft'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Handle this request'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Send to customer'), findsOneWidget);
    await _pump(t, const OrderDetailScreen(id: 'o1'));
    expect(find.textContaining('Balance ₦135,000', findRichText: true), findsOneWidget);
    await t.scrollUntilVisible(find.text('Delivery and timing'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Record a payment'), findsNothing); // only with payments:record
  });

  testWidgets('Job page: steps, the Now card, tabs', (t) async {
    await _pump(t, const RequestDetailScreen(id: 'j1'));
    expect(find.text('production'), findsOneWidget); // a step label (In production)
    expect(find.text('Sales: Ada · Production: Bayo'), findsOneWidget);
    expect(find.text('Hand over'), findsOneWidget);
    expect(find.textContaining('₦22,500 is still owed'), findsOneWidget);
    expect(find.text('Hand over and close'), findsOneWidget);
    await t.scrollUntilVisible(find.text('What they asked for'), 300, scrollable: _vertical());
    expect(find.text('What they asked for'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Money'), -300, scrollable: _vertical());
    await t.tap(find.text('Money'));
    await t.pumpAndSettle();
    expect(find.textContaining('Still to pay ₦22,500', findRichText: true), findsOneWidget);
    await t.ensureVisible(find.text('More'));
    await t.pumpAndSettle();
    await t.tap(find.text('More'));
    await t.pumpAndSettle();
    expect(find.text('Sales person and request status'), findsOneWidget);
    expect(find.text('Send to customer'), findsNothing); // the chat lives on its own tab now
  });

  testWidgets('Tasks: tabs with count, board, list, task drawer', (t) async {
    await _pump(t, const TasksScreen());
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('1'), findsWidgets); // open tasks on My tasks
    expect(find.text('Overdue'), findsOneWidget); // board badge
    expect(find.text('Send proof for letterheads'), findsNothing); // not mine
    await t.ensureVisible(find.text('All tasks')); // the tabs scroll sideways when they do not fit
    await t.pumpAndSettle();
    await t.tap(find.text('All tasks'));
    await t.pumpAndSettle();
    await t.tap(find.text('List'));
    await t.pumpAndSettle();
    expect(find.text('Send proof for letterheads'), findsOneWidget);
    await t.tap(find.text('Call the printer about stock'));
    await t.pumpAndSettle();
    expect(find.text('Checklist'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('New request: call-back prefill, button waits for the required fields', (t) async {
    await _pump(t, const NewRequestScreen(leadId: 'l1'));
    await t.scrollUntilVisible(find.textContaining('Customer name', findRichText: true), 300, scrollable: find.byType(Scrollable).first);
    expect(t.widgetList<TextField>(find.byType(TextField)).any((f) => f.controller?.text == 'Kabir Sani'), isTrue);
    expect(find.text('Website call-back'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Create request'), 300, scrollable: find.byType(Scrollable).first);
    final btn = t.widget<ZButton>(find.widgetWithText(ZButton, 'Create request'));
    expect(btn.onPressed, isNotNull);
  });

  testWidgets('My profile, My pay, Security, a collection code', (t) async {
    await _pump(t, const MyProfilePage());
    expect(find.text('No title set'), findsOneWidget);
    expect(find.text('Musa'), findsOneWidget); // reports to
    expect(find.text('Add photo'), findsOneWidget);
    await _pump(t, const MyPayPage());
    expect(find.text('₦150,000'), findsWidgets);
    expect(find.text('Export as CSV'), findsOneWidget);
    await _pump(t, const SecurityPage());
    expect(find.text('Since 01/12/2026 · 7 recovery codes left'), findsOneWidget);
    expect(find.text('Turn off'), findsNothing); // the role requires two-factor
    await _pump(t, const VerifyScreen(kind: 'o', keyRef: 'ZG-PR-2026-0004', sig: 'AB12CD34'));
    expect(
        find.text(
            'There is still ₦22,500 to pay. Collect it before handing over. If it is not paid, the job closes and the amount is recorded as owed.'),
        findsOneWidget);
    expect(find.text('Hand over and close'), findsOneWidget);
  });

  testWidgets('Approvals, customers, pricing and content', (t) async {
    await _pump(t, const ApprovalsPage());
    expect(find.textContaining('ZG-AP-2026-0001', findRichText: true), findsOneWidget);
    expect(find.text('₦260,000'), findsWidgets);
    expect(find.text('Approve and send'), findsOneWidget);
    await _pump(t, const CustomersPage());
    expect(find.text('Fatima Yusuf (test)'), findsOneWidget);
    expect(find.text('Last request'), findsWidgets);
    await _pump(t, const PricingPage());
    expect(find.text('₦200,500'), findsOneWidget);
    expect(find.text('for 100 pcs'), findsOneWidget);
    expect(find.text('Rules'), findsOneWidget);
    await t.tap(find.textContaining('Branded jotter', findRichText: true));
    await t.pumpAndSettle();
    expect(find.text('Edit product'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Price to customer'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Profit (23.19% of the price)'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Rules'));
    await t.pumpAndSettle();
    expect(find.text('Pricing rules'), findsOneWidget);
    expect(find.text('Overheads (%)'), findsOneWidget);
    await _pump(t, const ContentListPage(type: 'services'));
    expect(find.text('Flex banners'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    await _pump(t, const ContentEditPage(type: 'services', id: 'EC3cHsUrS28MCxutO018'));
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Zulhaco Prints'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Drop images or tap to choose'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('Hub, targets and monthly reports', (t) async {
    await _pump(t, const HubPage(hub: 'work'));
    expect(find.text('Requests'), findsWidgets);
    await _pump(t, const TargetsPage());
    expect(find.text('Zulhaco Prints'), findsOneWidget);
    expect(find.text('5 · no target'), findsOneWidget);
    await t.tap(find.text('Set targets'));
    await t.pumpAndSettle();
    expect(find.text('Zulhaco Prints: targets'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await _pump(t, const ReportsPage());
    expect(find.text('December 2026'), findsOneWidget);
    await _pump(t, const ReportPage(division: 'prints', month: '2026-12'));
    expect(find.text('MONTHLY REPORT'), findsOneWidget);
    expect(find.text('Revenue collected'), findsWidgets);
    await t.scrollUntilVisible(find.text('Submit for review'), 300,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    expect(find.text('Submit for review'), findsOneWidget);
    expect(find.text('Save draft'), findsOneWidget);
  });

  testWidgets('Marketing: overview, campaigns, feedback, calendar, SEO, broadcasts', (t) async {
    await _pump(t, const MarketingPage());
    expect(find.text('Requests, last 30 days'), findsOneWidget);
    expect(find.text('Lead sources (30 days)'), findsOneWidget);
    await t.tap(find.text('Campaigns').first);
    await t.pumpAndSettle();
    expect(find.text('Eid flyers 2026'), findsOneWidget);
    expect(find.text('Flyer QR code'), findsWidgets);
    await t.tap(find.text('New campaign'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Sallah Promo!');
    await t.pump();
    expect(find.text('sallah-promo'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await _pump(t, const MarketingPage(view: 'testimonials'));
    expect(find.text('Waiting for review (2)'), findsOneWidget);
    expect(find.text('Approve'), findsNWidgets(2));
    await _pump(t, const MarketingPage(view: 'calendar'));
    expect(find.text('Campaigns'), findsWidgets);
    expect(find.text('Posts'), findsOneWidget);
    await _pump(t, const MarketingPage(view: 'seo'));
    expect(find.text('No cover image'), findsOneWidget);
    await _pump(t, const MarketingPage(view: 'broadcasts'));
    expect(find.text('New year printing offer'), findsOneWidget);
    expect(find.text('0 customers agreed to receive news and offers.'), findsOneWidget);
    expect(slugify('Eid Flyers 2026 — Kano', 30), 'eid-flyers-2026-kano');
  });

  testWidgets('Finance: overview, invoices, ledger, expenses, budgets, payments', (t) async {
    await _pump(t, const FinancePage());
    expect(find.text('Finance'), findsWidgets);
    await _pump(t, const InvoicesPage());
    expect(find.text('INV-2026-0004'), findsOneWidget);
    expect(find.text('INV-2026-0005'), findsNothing); // paid: not on Open
    expect(find.text('Owed after handover'), findsOneWidget);
    await t.ensureVisible(find.text('Paid'));
    await t.pumpAndSettle();
    await t.tap(find.text('Paid'));
    await t.pumpAndSettle();
    expect(find.text('INV-2026-0005'), findsOneWidget);
    await _pump(t, const InvoicePage(id: '9DWUmgcTZDNxxPNRjBQF'));
    expect(find.text('INVOICE'), findsOneWidget);
    expect(find.text('Show the receipt'), findsOneWidget);

    await _pump(t, const LedgerPage());
    expect(find.text('Books are closed through'), findsOneWidget);
    await t.tap(find.text('Manual journal'));
    await t.pumpAndSettle();
    expect(find.text('Debits ₦0 · Credits ₦0'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'Owner top-up');
    await t.enterText(find.byType(TextField).at(1), '5,000');
    await t.enterText(find.byType(TextField).at(4), '5000');
    await t.pump();
    expect(find.text('Balanced'), findsOneWidget);
    _posts.clear();
    await t.tap(find.text('Post journal'));
    await t.pumpAndSettle();
    expect(_posts.single.$1, '/api/admin/ledger');
    expect(_posts.single.$2['lines'], [
      {'account': '1000', 'debit': 5000, 'credit': 0, 'division': null},
      {'account': '4900', 'debit': 0, 'credit': 5000, 'division': null},
    ]);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Payment ZG-AP-2026-0002 (INV-2026-0005)'));
    await t.pumpAndSettle();
    expect(find.text('Reverse journal'), findsOneWidget);
    expect(find.text('1000 Moniepoint operating account'), findsOneWidget);
    Navigator.of(t.element(find.text('Reverse journal')), rootNavigator: true).pop();
    await t.pumpAndSettle();

    await _pump(t, const ExpensesPage());
    expect(find.text('Delivery to Barnawa'), findsOneWidget);
    expect(find.text('Vinyl roll for banners'), findsNothing); // approved: on To pay
    _posts.clear();
    await t.tap(find.text('Reject'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Use the van');
    await t.tap(find.text('Reject').last);
    await t.pumpAndSettle();
    expect(_posts.single.$2, {'action': 'reject', 'id': 'HcQch9iebp4olhCNLsSu', 'note': 'Use the van'});
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('To pay'));
    await t.pumpAndSettle();
    expect(find.text('Mark paid'), findsOneWidget);
    await t.tap(find.text('New expense'));
    await t.pumpAndSettle();
    expect(find.text('Request an expense'), findsOneWidget);
    expect(find.text('Charge to fund'), findsNothing);
    Navigator.of(t.element(find.text('Request an expense')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await _pump(t, const BudgetsPage());
    expect(find.text('₦45,000 of ₦50,000'), findsOneWidget);
    expect(find.text('Set budget'), findsNWidgets(5));

    await _pump(t, const BooksPage());
    expect(find.text('Download as spreadsheets'), findsOneWidget);
    expect(find.text('Trial balance agrees'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Sales day book').last, 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Cash book'), findsWidgets);

    await _pump(t, const PaymentsPage());
    expect(find.text('Paystack is not configured yet. Add the keys in the hosting settings (see the README).'), findsNothing);
    expect(find.text('Needs a person (1)'), findsOneWidget);
    expect(find.text('The invoice was already paid by transfer.'), findsOneWidget);
    await t.ensureVisible(find.text('Refunds'));
    await t.tap(find.text('Refunds'));
    await t.pumpAndSettle();
    expect(find.text('Refund'), findsOneWidget);
  });

  testWidgets('Company records: assets and bank tabs', (t) async {
    await _pump(t, const RecordsPage(query: {'tab': 'assets'}));
    expect(find.text('Cost of assets in use'), findsOneWidget);
    expect(find.text('Add an asset'), findsOneWidget);
    await t.ensureVisible(find.text('HP laptop'));
    await t.pumpAndSettle();
    await t.tap(find.text('HP laptop'));
    await t.pumpAndSettle();
    expect(find.text('HP laptop'), findsNWidgets(3)); // the list link, the drawer title and its name field
    Navigator.of(t.element(find.text('HP laptop').last), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await _pump(t, const RecordsPage(key: ValueKey('bank'), query: {'tab': 'bank'}));
    expect(find.text('Match automatically'), findsOneWidget);
    expect(find.text('Bank statement closing'), findsOneWidget);
    await t.dragUntilVisible(find.text('SMS charges'), find.byType(ListView).first, const Offset(0, -300));
    expect(find.text('Undo'), findsWidgets);
    expect(find.text('Record'), findsWidgets);
  });

  testWidgets('Stock and suppliers: stock, suppliers, purchases and the purchase drawer', (t) async {
    await _pump(t, const InventoryPage());
    expect(find.text('Stock and suppliers'), findsOneWidget);
    expect(find.text('Low'), findsOneWidget);
    expect(find.text('Move'), findsWidgets);
    await t.tap(find.text('Move').first);
    await t.pumpAndSettle();
    expect(find.text('Move stock: A4 paper 80gsm'), findsOneWidget);
    Navigator.of(t.element(find.text('Move stock: A4 paper 80gsm')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await t.tap(find.text('Suppliers'));
    await t.pumpAndSettle();
    expect(find.text('Inactive'), findsOneWidget);
    expect(find.text('Ibrahim Sani · 08030000001'), findsOneWidget);

    await t.ensureVisible(find.text('Purchases')); // the tabs scroll inside their pill
    await t.pumpAndSettle();
    await t.tap(find.text('Purchases'));
    await t.pumpAndSettle();
    expect(find.text('PO-2026-0002'), findsOneWidget);
    await t.tap(find.text('New purchase'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Ink set');
    await t.enterText(find.byType(TextField).at(2), '65000');
    await t.pump();
    expect(find.text('Total ₦65,000'), findsOneWidget);
    await t.tap(find.text('Add a line'));
    await t.pumpAndSettle();
    Navigator.of(t.element(find.text('Submit for approval')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));
  });

  testWidgets('Payroll: runs, pay profile drawer, rules, a draft run and its line drawer', (t) async {
    await _pump(t, const PayrollPage());
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Awaiting approval'), findsOneWidget);

    await t.tap(find.text('Staff pay profiles'));
    await t.pumpAndSettle();
    expect(find.text('No pay profile'), findsWidgets);
    await t.tap(find.text('Edit').first);
    await t.pumpAndSettle();
    expect(find.text('Monthly basic pay (₦)'), findsOneWidget);
    expect(find.text('Bank account'), findsOneWidget);
    Navigator.of(t.element(find.text('Bank account')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await t.ensureVisible(find.text('Rules'));
    await t.pumpAndSettle();
    await t.tap(find.text('Rules'));
    await t.pumpAndSettle();
    expect(find.text('Deductions and employer contributions'), findsOneWidget);

    await _pump(t, const PayRunPage(id: '2026-11-1'));
    expect(find.text('Submit for approval'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Missing'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Missing'), findsOneWidget);
    await t.tap(find.text('Test Aid Staff'));
    await t.pumpAndSettle();
    expect(find.text('One-off adjustments this month'), findsOneWidget);
    expect(find.text('Net pay'), findsWidgets);
    Navigator.of(t.element(find.text('One-off adjustments this month')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await _pump(t, const PayRunPage(key: ValueKey('dec'), id: '2026-12-1'));
    expect(find.text('You prepared this run, so another person must approve it.'), findsOneWidget);
  });

  testWidgets('People, leave and recruitment: directory drawer, team requests, calendar, board and jobs', (t) async {
    await _pump(t, const PeoplePage());
    expect(find.text('Your team directory.'), findsOneWidget);
    expect(find.text('Test Accountant'), findsOneWidget);
    await t.tap(find.text('Test Accountant'));
    await t.pumpAndSettle();
    expect(find.text('accountant@zulhaco.test'), findsWidgets);
    Navigator.of(t.element(find.text('accountant@zulhaco.test').last), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await _pump(t, const LeavePage());
    expect(find.text('Test Prints Head'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Rejected'), findsOneWidget);
    await _pump(t, const LeavePage(key: ValueKey('cal'), tab: 'calendar'));
    expect(find.text('Approved leave'), findsOneWidget);
    expect(find.text('Campaigns'), findsNothing);

    await _pump(t, const RecruitmentPage());
    expect(find.text('All positions'), findsOneWidget);
    expect(find.text('Hauwa Sani'), findsOneWidget);
    await _pump(t, const RecruitmentPage(key: ValueKey('jobs'), tab: 'jobs'));
    expect(find.text('Video editor'), findsOneWidget);
    expect(find.text('Published'), findsOneWidget);
    expect(find.text('New job'), findsOneWidget);
  });

  testWidgets('Governance: deadlines, a locked resolution, registers with history, contracts and documents', (t) async {
    Future<void> close(String text) async {
      Navigator.of(t.element(find.text(text).last), rootNavigator: true).pop();
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 500));
    }

    await _pump(t, const GovernancePage());
    expect(find.text('VAT for November'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Mark filed'), findsNWidgets(2));
    await t.tap(find.text('Mark filed').first);
    await t.pumpAndSettle();
    expect(find.text('Reference or receipt number (optional)'), findsOneWidget);
    await close('Reference or receipt number (optional)');

    await _pump(t, const GovernancePage(key: ValueKey('res'), tab: 'res'));
    await t.ensureVisible(find.text('Open a Jaiz Bank account'));
    await t.pumpAndSettle();
    await t.tap(find.text('Open a Jaiz Bank account'));
    await t.pumpAndSettle();
    expect(find.text('This resolution is locked.'), findsOneWidget);
    expect(find.text('Outcome'), findsNothing);
    await close('This resolution is locked.');

    await _pump(t, const GovernancePage(key: ValueKey('reg'), tab: 'registers'));
    expect(find.text('Members (shareholders)'), findsOneWidget);
    await t.ensureVisible(find.text('Test Director A'));
    await t.pumpAndSettle();
    await t.tap(find.text('Test Director A'));
    await t.pumpAndSettle();
    expect(find.text('Show earlier versions (1)'), findsOneWidget);
    expect(find.text('Supporting documents'), findsOneWidget);
    expect(find.text('Delete'), findsNothing); // statutory: never deleted
    await close('Supporting documents');

    await _pump(t, const GovernancePage(key: ValueKey('con'), tab: 'contracts'));
    expect(find.text('Shop or office lease'), findsOneWidget);
    expect(find.text('Ends in 25 day(s)'), findsOneWidget);

    await _pump(t, const GovernancePage(key: ValueKey('docs'), tab: 'docs'));
    expect(find.text('Expires in 41 day(s)'), findsOneWidget);
    expect(find.text('Edit'), findsNWidgets(2));
  });

  testWidgets('Aid funds, donations and privacy requests', (t) async {
    await _pump(t, const AidPage());
    expect(find.text('Aid funds'), findsOneWidget);
    expect(find.text('Educational support'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Fatima Yusuf'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Fatima Yusuf'), findsOneWidget);
    await _pump(t, const DonationsPage());
    expect(find.text('pending'), findsOneWidget);
    expect(find.text('Anonymous'), findsOneWidget);
    await _pump(t, const PrivacyPage());
    expect(find.text('client@zulhaco.test'), findsOneWidget);
    expect(find.text('Dismiss'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    await t.tap(find.text('Erase'));
    await t.pumpAndSettle();
    expect(find.text('Erase data for client@zulhaco.test?'), findsOneWidget);
    Navigator.of(t.element(find.text('Erase data for client@zulhaco.test?')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));
  });

  testWidgets('Accounts, roles, settings, activity and system health', (t) async {
    _posts.clear();
    await _pump(t, const UsersPage());
    expect(find.text('Accounts'), findsWidgets);
    expect(find.text('Protected'), findsOneWidget);
    expect(find.text('Director'), findsOneWidget);
    expect(find.text('CEO · All'), findsOneWidget);
    await t.tap(find.text('Add staff'));
    await t.pumpAndSettle();
    expect(find.text('Add staff member'), findsOneWidget);
    expect(find.text('Roles (one person can hold several)'), findsOneWidget);
    await t.tap(find.text('Add another role'));
    await t.pumpAndSettle();
    expect(find.text('Remove this role'), findsNWidgets(2));
    Navigator.of(t.element(find.text('Add staff member')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await _pump(t, const RolesPage());
    expect(find.text('Roles and permissions'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    await t.ensureVisible(find.text('Print checker'));
    await t.pumpAndSettle();
    await t.tap(find.text('Print checker'));
    await t.pumpAndSettle();
    expect(find.text('Edit Print checker'), findsOneWidget);
    expect(find.text('Save role'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    Navigator.of(t.element(find.text('Edit Print checker')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));
    await t.ensureVisible(find.text('Super Admin'));
    await t.pumpAndSettle();
    await t.tap(find.text('Super Admin'));
    await t.pumpAndSettle();
    expect(find.text('Super Admin (built-in)'), findsOneWidget);
    expect(find.text('Save role'), findsNothing); // built-in roles are locked
    Navigator.of(t.element(find.text('Super Admin (built-in)')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await _pump(t, const ActivityPage());
    expect(find.text('Activity log'), findsOneWidget);
    await t.tap(find.textContaining('Members (shareholders)').first);
    await t.pumpAndSettle();
    expect(find.text('Who'), findsOneWidget);
    expect(find.text('Test CFO (cfo@zulhaco.test)'), findsOneWidget);
    Navigator.of(t.element(find.text('Who')), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));

    await _pump(t, const SystemPage());
    expect(find.text('Response-time reminders'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Session signing key'), 300, scrollable: _vertical());
    await t.pumpAndSettle();
    expect(find.text('Set'), findsWidgets);
    await t.scrollUntilVisible(find.text('Clear and go live'), 300, scrollable: _vertical());
    await t.pumpAndSettle();
    await t.tap(find.text('Clear and go live'));
    await t.pumpAndSettle();
    expect(find.textContaining('switches test data off on this site for good'), findsOneWidget);

    await _pump(t, const SettingsPage());
    expect(find.text('Contact details'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Save settings'), 300, scrollable: _vertical());
    await t.pumpAndSettle();
    await t.tap(find.text('Save settings'));
    await t.pumpAndSettle();
    final saved = _posts.last;
    expect(saved.$1, '/api/admin/settings');
    expect(saved.$2['phones'], ['09061753717', '07036030662']);
    expect(saved.$2['schedule']['0'], isNull);
    expect(saved.$2['schedule']['1'], [540, 1020]);
    expect(saved.$2['leaveTypes'].length, 5);
    expect(saved.$2['spendLimits'], {'eitherDirectorUpTo': 50000, 'cfoUpTo': 250000});
    await t.pump(const Duration(seconds: 5)); // the toast
  });

  testWidgets('Job label and payslip, with their PDFs', (t) async {
    await _pump(t, const JobLabelPage(id: 'o1'));
    expect(find.text('ZG-PR-2026-0004'), findsOneWidget);
    expect(find.text('Print label'), findsOneWidget);
    expect(find.text('Download PDF'), findsNothing); // labels print only, as on the website
    expect(find.text('Scan to open this job'), findsOneWidget);
    await _pump(t, const PayslipPage(id: 'ps1'));
    expect(find.text('PAYSLIP'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    await t.ensureVisible(find.text('NET PAY'));
    expect(find.text('Pension (employee)'), findsOneWidget);
    final pay = docData['/api/app/pay/ps1'] as Map;
    final bytes = await t.runAsync(() async {
      final doc = Map.from(pay['doc'] as Map);
      final a = await buildDocPdf(Map.from(doc['sheet'] as Map), [...documentParts(doc), const DPTotals([('Net pay', 'N1', true)])]);
      final b = await buildLabelPdf(docData['/api/app/orders/o1/label'] as Map);
      return [a, b];
    });
    for (final x in bytes!) {
      expect(String.fromCharCodes(x.take(5)), '%PDF-');
    }
  });

  testWidgets('Sign in and code screens', (t) async {
    await _pump(t, const LoginScreen());
    expect(find.text('Staff sign in'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    await _pump(t, const CodeScreen());
    await t.tap(find.text('I can’t use my phone'));
    await t.pumpAndSettle();
    expect(find.text('Recovery code'), findsOneWidget);
  });

  test('scanned and typed codes', () {
    expect(typedCode('zg-pr-2026-0004 · ab12cd34'), '/v/o/ZG-PR-2026-0004/AB12CD34');
    expect(typedCode('hello'), isNull);
    expect(scanTarget('https://evil.example/admin/orders/1'), isNull);
    expect(scanTarget('/admin/orders/1'), '/admin/orders/1');
    expect(scanTarget('/elsewhere'), isNull);
  });

  testWidgets('large text and dark mode still fit', (t) async {
    await _pump(t, const Shell(), scale: 1.3, b: Brightness.dark);
    await _pump(t, const RequestDetailScreen(id: 'r1'), scale: 1.3);
    await _pump(t, const OrderDetailScreen(id: 'o1'), scale: 1.3);
    await _pump(t, const TasksScreen(), scale: 1.3, b: Brightness.dark);
    await _pump(t, const NewRequestScreen(), scale: 1.3);
    await _pump(t, const SecurityPage(), scale: 1.3, b: Brightness.dark);
    await _pump(t, const MyPayPage(), scale: 1.3);
    await _pump(t, const ScanScreen(), scale: 1.3);
  });
}
