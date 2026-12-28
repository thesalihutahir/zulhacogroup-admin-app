/// What money was spent on: the plain name of each kind, and a first guess from what the person typed
/// (lib/core/spend.js and lib/core/ledger.js on the website, kept the same).
const _label = {
  'Outsourced printing': 'Print shops',
  'Materials and supplies': 'Printing materials',
  'Job delivery and dispatch': 'Delivering a job',
  'Operator and job labour': 'Labour for a job',
  'Transport and delivery': 'Transport',
  'Utilities': 'Power and fuel',
  'Marketing': 'Adverts and marketing',
  'Professional fees': 'Lawyers, tax and CAC',
  'Software and subscriptions': 'Website and software',
  'Equipment': 'Small equipment',
  'Other': 'Something else',
};
String spendLabel(String c) => _label[c] ?? c;

final _guess = <(String, RegExp)>[
  ('Bank charges', RegExp(r'\b(bank|sms|transfer|pos) (charge|fee)s?\b|\bstamp duty\b')),
  ('Rent', RegExp(r'\brent\b')),
  ('Repairs and maintenance', RegExp(r'\b(repair|fix(ing)?|servic(e|ing)|maintenance|spare parts?|technician|mechanic)\b')),
  ('Utilities', RegExp(r'\b(diesel|fuel|petrol|generator|gen|nepa|phcn|kaedco|electricity|light bill|power|solar|water)\b')),
  ('Phone and internet', RegExp(r'\b(data|airtime|internet|wifi|recharge|mtn|airtel|glo|9mobile|phone bill)\b')),
  ('Outsourced printing', RegExp(r'\b(print(ed|ing)? (shop|by|at|job)|outsourc\w*|di print\w*|flex print\w*|large format)\b')),
  (
    'Materials and supplies',
    RegExp(
        r'\b(paper|reams?|ink|toner|vinyl|sticker|sav|flex|banner|laminat\w*|card ?stock|envelopes?|blanks?|t-?shirts?|mugs?|materials?|glue|cartridge)\b')
  ),
  ('Job delivery and dispatch', RegExp(r'\b(deliver\w*|dispatch|waybill|rider|courier)\b')),
  ('Transport and delivery', RegExp(r'\b(transport|taxi|keke|bolt|uber|bus fare|fare|trip|travel)\b')),
  ('Operator and job labour', RegExp(r'\b(labou?r|workmanship|operator|casual worker|helper|tailor)\b')),
  ('Marketing', RegExp(r'\b(advert\w*|ads?|marketing|promo\w*|facebook|instagram|flyers? for us|signboard)\b')),
  ('Professional fees', RegExp(r'\b(lawyer|legal|cac|tax adviser|accountant|audit\w*|consult\w*|registration)\b')),
  ('Software and subscriptions', RegExp(r'\b(software|subscription|hosting|domain|cloudflare|canva|adobe|website|app)\b')),
  ('Aid and charity given', RegExp(r'\b(charity|sadaqa\w*|zakat|donat\w*|aid)\b')),
  ('Training', RegExp(r'\b(training|course|workshop|class)\b')),
  ('Equipment', RegExp(r'\b(printer|laptop|computer|monitor|chair|table|machine|cutter|equipment|fan|inverter|battery)\b')),
];

/// The likeliest kind for a description, or "" when nothing fits.
String guessSpend(String text) {
  final t = text.toLowerCase();
  return _guess.where((g) => g.$2.hasMatch(t)).firstOrNull?.$1 ?? '';
}

/// The account each kind of spending goes to in the books.
const expenseAccount = {
  'Outsourced printing': '5010',
  'Materials and supplies': '5020',
  'Job delivery and dispatch': '5030',
  'Operator and job labour': '5040',
  'Transport and delivery': '6150',
  'Utilities': '6110',
  'Phone and internet': '6120',
  'Rent': '6100',
  'Repairs and maintenance': '6180',
  'Marketing': '6140',
  'Professional fees': '6170',
  'Software and subscriptions': '6130',
  'Bank charges': '6160',
  'Aid and charity given': '6190',
  'Training': '6200',
  'Equipment': '6210',
  'Other': '6900',
};
