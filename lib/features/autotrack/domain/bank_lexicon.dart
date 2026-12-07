/// The words banks use in payment notifications, by language. Add a
/// language by adding its words to each list; the parser builds its
/// patterns from these.
///
/// English, German, French, Spanish, Italian, Dutch, Portuguese, Polish,
/// Swedish, Danish, Norwegian, Finnish, Romanian and Czech.
abstract final class BankLexicon {
  /// Never a payment: codes, failures, requests, reminders.
  static const List<String> ignore = [
    // English
    'otp', 'one time', 'one-time', 'passcode', 'verification', 'verify',
    'security code', 'login', 'log in', 'sign in', 'signin', 'password',
    'declined', 'failed', 'unsuccessful', 'insufficient', 'reversed',
    'cancelled', 'canceled', 'requested', 'request from', 'requests',
    'due on', 'due date', 'statement is ready', 'minimum payment',
    'reminder', 'scheduled for', 'will be taken', 'upcoming', 'code',
    // German
    'tan', 'abgelehnt', 'fehlgeschlagen', 'storniert', 'erinnerung',
    'fällig', 'anfrage', 'angefordert',
    // French
    'refusé', 'refusée', 'échoué', 'échouée', 'annulé', 'annulée',
    'rappel', 'échéance', 'demande',
    // Spanish
    'código', 'rechazado', 'rechazada', 'denegado', 'denegada', 'fallido',
    'fallida', 'cancelado', 'cancelada', 'recordatorio', 'vence',
    'solicitud',
    // Italian
    'codice', 'rifiutato', 'rifiutata', 'negato', 'negata', 'fallito',
    'fallita', 'annullato', 'annullata', 'promemoria', 'scadenza',
    'richiesta',
    // Dutch
    'geweigerd', 'mislukt', 'geannuleerd', 'herinnering', 'verzoek',
    'betaalverzoek',
    // Portuguese
    'recusado', 'recusada', 'falhou', 'lembrete', 'vencimento',
    // Polish
    'kod', 'odrzucona', 'odrzucono', 'nieudana', 'anulowana',
    'przypomnienie', 'prośba',
    // Swedish
    'nekad', 'nekades', 'misslyckades', 'avbruten', 'påminnelse',
    'förfaller', 'begäran',
    // Danish, Norwegian
    'kode', 'afvist', 'avvist', 'mislykkedes', 'mislyktes', 'annulleret',
    'kansellert', 'påmindelse', 'anmodning', 'forespørsel',
    // Finnish
    'koodi', 'hylätty', 'epäonnistui', 'peruttu', 'muistutus', 'pyyntö',
    // Romanian
    'cod', 'respinsă', 'respinsa', 'eșuat', 'esuat', 'anulat', 'memento',
    'solicitare',
    // Czech
    'kód', 'zamítnuta', 'zamítnuto', 'neúspěšná', 'zrušeno', 'připomínka',
    'žádost',
  ];

  /// Marketing: what could happen, not what did.
  static const List<String> promo = [
    // English
    'could', 'might', 'up to', 'earn', 'win', 'chance', 'refer',
    'referral', 'invite', 'friend', 'apply', 'eligible', 'preapproved',
    'pre-approved', 'approved for', 'upgrade', 'premium', 'subscribe',
    'trial', 'free', 'deal', 'deals', 'exclusive', 'limited time', 'bonus',
    'reward', 'rewards', 'voucher', 'coupon', 'discount', 'sale',
    'black friday', 'cyber monday', 'loan', 'borrow', 'credit limit',
    'limit increase', 'overdraft', 'invest', 'investing', 'stocks',
    'crypto', 'did you know', 'learn more', 'find out', 'tap to',
    "don't miss", 'don’t miss', 'last chance', 'new feature',
    'now available', 'introducing', 'get paid early', 'switch', 'unlock',
    'join', 'treat yourself', 'save money', 'save up', 'start saving',
    'when you', 'if you', 'for just', 'only', 'per month', 'a month',
    'from just', 'starting at', 'cashback offer', 'offer', 'promo',
    // German
    'gewinnen', 'gewinne', 'angebot', 'rabatt', 'jetzt', 'gratis',
    'kostenlos', 'sichern', 'prämie', 'empfehlen', 'freunde',
    // French
    'offre', 'offert', 'offerts', 'gagnez', 'gagner', 'remise',
    'réduction', 'parrainage', 'gratuit', 'profitez',
    // Spanish
    'oferta', 'descuento', 'gana', 'invita', 'aprovecha', 'regalo',
    // Italian
    'offerta', 'sconto', 'vinci', 'approfitta',
    // Dutch
    'aanbieding', 'korting', 'winnen', 'nodig uit', 'profiteer',
    // Portuguese
    'desconto', 'ganhe', 'grátis', 'convide', 'aproveite',
    // Polish
    'promocja', 'rabat', 'wygraj', 'za darmo', 'zaproś',
    // Swedish
    'erbjudande', 'vinn', 'bjud in',
    // Danish, Norwegian
    'tilbud', 'vind', 'inviter',
    // Finnish
    'tarjous', 'alennus', 'voita', 'ilmainen', 'kutsu',
    // Romanian
    'ofertă', 'reducere', 'câștigă', 'castiga', 'gratuit', 'invită',
    // Czech
    'nabídka', 'sleva', 'vyhrajte', 'zdarma', 'pozvěte',
  ];

  /// Money came in.
  static const List<String> credit = [
    // English
    'received', 'receive', 'deposit', 'deposited', 'credited', 'refund',
    'refunded', 'paid you', 'sent you', 'incoming', 'salary', 'money in',
    'added to your', 'top up', 'top-up', 'topup', 'topped up', 'you got',
    'transfer from', 'from', 'interest paid',
    // German
    'gutschrift', 'eingang', 'zahlungseingang', 'erhalten',
    'gutgeschrieben', 'rückerstattung',
    // French
    'reçu', 'reçue', 'recu', 'virement reçu', 'crédité', 'créditée',
    'remboursement', 'versement',
    // Spanish
    'recibido', 'recibida', 'has recibido', 'ingreso', 'abono',
    'reembolso', 'devolución', 'transferencia recibida',
    // Italian
    'ricevuto', 'ricevuta', 'ricevuti', 'accredito', 'accreditato',
    'rimborso', 'bonifico ricevuto',
    // Dutch
    'ontvangen', 'bijschrijving', 'bijgeschreven', 'terugbetaling',
    'teruggestort',
    // Portuguese
    'recebido', 'recebida', 'recebeu', 'creditado', 'depósito', 'estorno',
    // Polish
    'wpływ', 'otrzymano', 'otrzymałeś', 'otrzymałaś', 'uznanie', 'zwrot',
    'przelew przychodzący',
    // Swedish
    'insättning', 'inbetalning', 'mottagit', 'har fått', 'återbetalning',
    // Danish, Norwegian
    'modtaget', 'modtog', 'indbetaling', 'indsat', 'refusion', 'mottatt',
    'mottok', 'innbetaling', 'innskudd', 'refusjon', 'tilbakebetaling',
    // Finnish
    'saapunut', 'vastaanotettu', 'hyvitys', 'palautus', 'talletus',
    // Romanian
    'primit', 'primită', 'încasare', 'încasat', 'rambursare', 'creditat',
    // Czech
    'příchozí', 'přijato', 'připsáno', 'vrácení', 'vratka',
  ];

  /// "Anna sent you €20" in each language: always income, even when a
  /// debit word ("paid", "envoyé") is also there.
  static const List<String> strongCredit = [
    'paid you',
    'sent you',
    'refund',
    'hat dir',
    'dir gesendet',
    "t'a envoyé",
    'vous a envoyé',
    'te ha enviado',
    'te envió',
    'ti ha inviato',
    'heeft je',
    'te enviou',
    'wysłał ci',
    'wysłała ci',
    'skickade',
    'har sendt dig',
    'sendte deg',
    'lähetti sinulle',
    'ți-a trimis',
    'vám poslal',
  ];

  /// Money went out.
  static const List<String> debit = [
    // English
    'spent', 'spend', 'paid', 'payment', 'purchase', 'purchased',
    'debited', 'debit', 'withdrawn', 'withdrawal', 'withdrew', 'charged',
    'charge', 'sent', 'transfer to', 'money out', 'direct debit',
    'standing order', 'card', 'transaction', 'at', 'mobile load', 'load',
    'easyload', 'recharge', 'bill',
    // German
    'zahlung', 'bezahlt', 'abbuchung', 'abgebucht', 'lastschrift',
    'kartenzahlung', 'kartenumsatz', 'umsatz', 'überweisung', 'belastung',
    'belastet', 'abhebung', 'einkauf',
    // French
    'paiement', 'payé', 'achat', 'débit', 'débité', 'prélèvement',
    'retrait', 'virement envoyé', 'dépense',
    // Spanish
    'pago', 'pagado', 'compra', 'cargo', 'cargado', 'retiro', 'retirada',
    'transferencia enviada', 'gasto', 'adeudo',
    // Italian
    'pagamento', 'pagato', 'acquisto', 'addebito', 'addebitato',
    'prelievo', 'bonifico inviato', 'spesa',
    // Dutch
    'betaling', 'betaald', 'aankoop', 'afschrijving', 'afgeschreven',
    'pinbetaling', 'opname', 'overboeking',
    // Portuguese
    'debitado', 'levantamento', 'saque', 'transferência enviada',
    // Polish
    'płatność', 'zapłacono', 'zakup', 'obciążenie', 'wypłata',
    'transakcja', 'przelew wychodzący',
    // Swedish
    'köp', 'betalning', 'betalat', 'uttag', 'dragning', 'dragit',
    'korttransaktion',
    // Danish, Norwegian
    'køb', 'betalt', 'hævning', 'trukket', 'kjøp', 'uttak', 'varekjøp',
    // Finnish
    'maksu', 'osto', 'nosto', 'veloitus', 'korttiosto',
    // Romanian
    'plată', 'plata', 'cumpărare', 'tranzacție', 'retragere', 'debitare',
    // Czech
    'platba', 'nákup', 'výběr', 'odchozí', 'zaplaceno', 'transakce',
  ];

  /// Words just before the account balance ("Balance: £85.00").
  static const List<String> balance = [
    'balance',
    'bal',
    'available',
    'avl',
    'kontostand',
    'verfügbar',
    'saldo',
    'solde',
    'disponible',
    'disponibile',
    'beschikbaar',
    'disponível',
    'dostępne',
    'tillgängligt',
    'disponibel',
    'tilgjengelig',
    'käytettävissä',
    'sold',
    'zůstatek',
  ];

  /// Before the payee of a spend: "at Pret", "bei REWE", "chez Carrefour".
  static const List<String> payeeBefore = [
    'at',
    'to',
    'with',
    'an',
    'bei',
    'chez',
    'à',
    'en',
    'a',
    'presso',
    'bij',
    'aan',
    'em',
    'no',
    'na',
    'para',
    'w',
    'u',
    'hos',
    'på',
    'till',
    'til',
    'i',
    'la',
    'către',
    'v',
  ];

  /// Before the payer of income: "from ACME", "von Anna", "de Jean".
  static const List<String> payerBefore = [
    'from',
    'von',
    'de',
    'da',
    'van',
    'de la',
    'od',
    'från',
    'fra',
  ];

  /// Words that end a payee's name ("at Pret on 3 May", "bei REWE mit").
  static const List<String> afterName = [
    'on',
    'using',
    'via',
    'for',
    'with',
    'card',
    'ending',
    'today',
    'was',
    'has',
    'is',
    'mit',
    'am',
    'karte',
    'avec',
    'le',
    'carte',
    'con',
    'el',
    'tarjeta',
    'il',
    'carta',
    'met',
    'op',
    'kaart',
    'com',
    'cartão',
    'z',
    'kartą',
    'med',
    'kort',
    'den',
    'kortti',
    'cu',
    'card-ul',
    'kartou',
  ];

  /// Headings that are not a merchant ("Payment", "Zahlung").
  static const List<String> genericTitles = [
    'payment',
    'purchase',
    'transaction',
    'card',
    'spent',
    'money',
    'notification',
    'alert',
    'zahlung',
    'kartenzahlung',
    'paiement',
    'achat',
    'pago',
    'compra',
    'pagamento',
    'acquisto',
    'betaling',
    'płatność',
    'köp',
    'betalning',
    'køb',
    'kjøp',
    'maksu',
    'plată',
    'platba',
    'umsatz',
  ];
}
