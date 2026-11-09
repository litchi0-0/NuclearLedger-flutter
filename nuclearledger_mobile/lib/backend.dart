import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'account_session.dart';
import 'ledger.dart';

Uri configuredBackend() {
  const override = String.fromEnvironment('LEDGER_API_URL');
  return Uri.parse(override.isEmpty ? 'https://www.cshyt.com/api' : override);
}

class ApiError implements Exception {
  const ApiError(this.message, {this.expired = false});
  final String message;
  final bool expired;
  @override
  String toString() => message;
}

typedef LedgerAccount = ({int id, String name});
typedef ImportResult = ({
  int saved,
  int skipped,
  List<Entry> entries,
  DateTime? newest,
  ApiError? error,
});

class LedgerBackend {
  LedgerBackend(this.base, this.appKey, {http.Client? client})
    : _client = client ?? http.Client();

  factory LedgerBackend.configured() => LedgerBackend(
    configuredBackend(),
    const String.fromEnvironment(
      'LEDGER_APP_KEY',
      defaultValue: 'nl_flutter_2026',
    ),
  );

  final Uri base;
  final String appKey;
  final http.Client _client;
  AccountSession? session;
  String get sessionScope => '$base|$appKey';
  String? get _token => session?.token;

  void close() {
    session = null;
    _client.close();
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, Object>? body,
    bool auth = true,
    Map<String, String>? query,
  }) async {
    final request = http.Request(
      method,
      base.replace(
        path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/$path',
        queryParameters: query,
      ),
    );
    request.followRedirects = false;
    request.headers['X-App-Key'] = appKey;
    if (auth) request.headers['Authorization'] = 'Bearer $_token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const ApiError('服务器响应超时，请重试');
    } on http.ClientException {
      throw const ApiError('无法连接服务器，请检查网络和后端地址');
    }
    Map<String, dynamic>? envelope;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) envelope = decoded;
    } on FormatException {
      // A proxy or the security filter can return a non-JSON response.
    }
    final status = response.statusCode;
    final code = envelope?['code'];
    if (auth && (status == 401 || status == 403 || code == 401)) {
      throw const ApiError('登录已失效，请重新登录', expired: true);
    }
    if (status < 200 || status >= 300 || code != 200) {
      final message = envelope?['message'];
      throw ApiError(
        message is String && message.isNotEmpty
            ? message
            : '服务器请求失败（HTTP $status）',
      );
    }
    return envelope?['data'];
  }

  Future<void> login(
    String username,
    String password, {
    bool register = false,
  }) async {
    final body = {'username': username, 'password': password};
    if (register) {
      await _request('POST', 'auth/register', body: body, auth: false);
    }
    final data = await _request('POST', 'auth/login', body: body, auth: false);
    final token = data is Map ? data['token'] : null;
    if (token is! String || token.isEmpty) throw const ApiError('登录响应缺少令牌');
    session = (username: username, token: token);
  }

  Future<List<({int id, String question, String reply, String? summary})>>
  walnutHistory({int? before}) async => [
    for (final row in await _request(
      'GET',
      'walnut/history',
      query: before == null ? null : {'before': '$before'},
    ) as List)
      (
        id: row['id'] as int,
        question: row['question'] as String,
        reply: row['reply'] as String,
        summary: row['summary'] as String?,
      ),
  ];

  Future<void> saveWalnutExchange(
    String question,
    String reply,
    String? summary,
  ) async {
    await _request(
      'POST',
      'walnut/history',
      body: {
        'question': question,
        'reply': reply,
        if (summary != null)
          'summary': String.fromCharCodes(summary.runes.take(700)),
      },
    );
  }

  Future<List<Entry>> entries() async => [
    for (final row in await _request('GET', 'transactions') as List)
      _decodeEntry(row as Map<String, dynamic>),
  ];

  Future<List<LedgerAccount>> accounts() async => [
    for (final row in await _request('GET', 'accounts') as List)
      (id: row['id'] as int, name: row['name'] as String),
  ];

  Future<Map<(String, String), int>> _categories() async => {
    for (final row in await _request('GET', 'categories') as List)
      (row['type'] as String, row['name'] as String): row['id'] as int,
  };

  Future<int> _category(Entry entry, Map<(String, String), int> known) async {
    final key = (_type(entry), entry.category);
    if (known[key] case final id?) return id;
    final result = await _request(
      'POST',
      'categories',
      body: {'name': entry.category, 'type': key.$1},
    );
    return known[key] = result['id'] as int;
  }

  Future<Entry> writeEntry(
    Entry entry,
    int accountId, {
    Entry? existing,
  }) async {
    _validate(entry);
    return _write(entry, accountId, await _categories(), existing: existing);
  }

  Future<Entry> _write(
    Entry entry,
    int accountId,
    Map<(String, String), int> known, {
    Entry? existing,
  }) async {
    final categoryId = await _category(entry, known);
    final id = existing?.id;
    final time = existing?.serverTime ?? '00:00:00';
    final row = await _request(
      id == null ? 'POST' : 'PUT',
      id == null ? 'transactions' : 'transactions/$id',
      body: {
        'accountId': accountId,
        'categoryId': categoryId,
        'amount': entry.cents / 100,
        'type': _type(entry),
        'note': entry.note,
        'transactionDate': '${dayLabel(entry.date)} $time',
      },
    );
    return _decodeEntry(row as Map<String, dynamic>);
  }

  Future<void> deleteEntry(int id) async =>
      _request('DELETE', 'transactions/$id');

  Future<ImportResult> importEntries(
    List<Entry> incoming,
    int accountId, {
    bool dedupeAcrossAccounts = false,
    void Function(int saved, int pending)? onProgress,
  }) async {
    for (final entry in incoming) {
      _validate(entry);
    }
    final current = await entries();
    final added = mergeImport(
      dedupeAcrossAccounts
          ? current
          : current.where((e) => e.accountId == accountId),
      incoming,
    );
    final skipped = incoming.length - added.length;
    final known = added.isEmpty
        ? <(String, String), int>{}
        : await _categories();
    var saved = 0;
    DateTime? newest;
    ApiError? error;
    onProgress?.call(saved, added.length);
    for (final entry in added) {
      try {
        current.add(await _write(entry, accountId, known));
        saved++;
        if (newest == null || entry.date.isAfter(newest)) newest = entry.date;
        onProgress?.call(saved, added.length);
      } on ApiError catch (e) {
        error = e;
        break;
      }
    }
    return (
      saved: saved,
      skipped: skipped,
      entries: current,
      newest: newest,
      error: error,
    );
  }

  static String _type(Entry entry) => entry.income ? 'income' : 'expense';

  static void _validate(Entry entry) {
    if (entry.date.year < 1000) throw const ApiError('后端账单日期须为 1000 年及以后');
    if (entry.category.runes.length > 50) throw const ApiError('类别不能超过 50 个字');
    if (entry.note.runes.length > 255) throw const ApiError('备注不能超过 255 个字');
  }

  static Entry _decodeEntry(Map<String, dynamic> row) {
    final timestamp = row['transactionDate'] as String;
    final date = DateTime.parse(timestamp.substring(0, 10));
    final amount = row['amount'];
    final cents = parseCents(amount.toString());
    if (cents == null) throw const ApiError('服务器账单金额格式不正确');
    return Entry(
      date,
      row['type'] == 'income',
      row['categoryName'] as String,
      cents,
      (row['note'] as String? ?? '').trim(),
      id: row['id'] as int,
      accountId: row['accountId'] as int,
      accountName: row['accountName'] as String?,
      serverTime: timestamp.substring(11, 19),
    );
  }
}
