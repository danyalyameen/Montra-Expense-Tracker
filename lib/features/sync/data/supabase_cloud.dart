import 'dart:io';

import 'package:expense_tracker/features/sync/domain/cloud_auth.dart';
import 'package:expense_tracker/features/sync/domain/cloud_store.dart';
import 'package:expense_tracker/features/sync/domain/receipt_sync.dart';
import 'package:expense_tracker/features/sync/domain/record_codec.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// [CloudStore] on Supabase: records in `sync_records`, written through
/// `push_records()` so row level security and last-write-wins apply.
final class SupabaseCloudStore implements CloudStore {
  SupabaseCloudStore(this._client);

  final SupabaseClient _client;

  @override
  Future<void> push(List<OutgoingRecord> records) async {
    try {
      await _client.rpc<void>(
        'push_records',
        params: {
          'records': [for (final r in records) r.toJson()],
        },
      );
    } on PostgrestException catch (e) {
      // 42501: row level security refused the write (no Pro on the server).
      if (e.code == '42501') throw const CloudPermissionException();
      rethrow;
    }
  }

  @override
  Future<List<RemoteRecord>> pull({
    required DateTime since,
    required int afterSeq,
    int limit = 1000,
  }) async {
    final rows = await _client
        .from('sync_records')
        .select('kind,id,data,deleted,updated_at,server_updated_at,server_seq')
        .gt('server_updated_at', since.toUtc().toIso8601String())
        .gt('server_seq', afterSeq)
        .order('server_seq')
        .limit(limit);
    return [
      for (final row in rows)
        if (RecordKind.fromWire(row['kind'] as String) case final kind?)
          RemoteRecord(
            kind: kind,
            id: row['id'] as String,
            data: (row['data'] as Map?)?.cast<String, Object?>(),
            deleted: row['deleted'] as bool,
            updatedAt: DateTime.parse(row['updated_at'] as String).toUtc(),
            serverUpdatedAt: DateTime.parse(row['server_updated_at'] as String)
                .toUtc(),
            seq: (row['server_seq'] as num).toInt(),
          ),
    ];
  }

  @override
  Future<void> refreshEntitlement() async {
    await _client.functions.invoke('refresh-entitlement');
  }
}

/// [CloudAuth] with Supabase email one-time codes.
final class SupabaseCloudAuth implements CloudAuth {
  SupabaseCloudAuth(this._client);

  final SupabaseClient _client;

  static CloudUser? _user(User? user) =>
      user == null ? null : CloudUser(id: user.id, email: user.email);

  @override
  bool get available => true;

  @override
  CloudUser? get currentUser => _user(_client.auth.currentUser);

  @override
  Stream<CloudUser?> get changes =>
      _client.auth.onAuthStateChange.map((s) => _user(s.session?.user));

  @override
  Future<void> sendCode(String email) async {
    try {
      await _client.auth.signInWithOtp(email: email, shouldCreateUser: true);
    } on AuthException catch (e) {
      throw CloudAuthException(_friendly(e));
    }
  }

  @override
  Future<void> verifyCode(String email, String code) async {
    try {
      await _client.auth.verifyOTP(
        email: email,
        token: code,
        type: OtpType.email,
      );
    } on AuthException catch (e) {
      throw CloudAuthException(_friendly(e));
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> deleteAccount() async {
    await _client.functions.invoke('delete-account');
    await _client.auth.signOut();
  }

  static String _friendly(AuthException e) {
    final message = e.message.toLowerCase();
    if (message.contains('expired') || message.contains('invalid')) {
      return 'That code is wrong or has expired. Ask for a new one.';
    }
    if (message.contains('rate') || e.statusCode == '429') {
      return 'Too many tries. Wait a minute, then try again.';
    }
    if (message.contains('email')) return 'Check the email address.';
    return 'Could not sign in. Check your connection and try again.';
  }
}

/// [ReceiptCloud] on Cloudflare R2, through short-lived links from the
/// `receipt-url` Edge Function (the R2 keys never reach the app).
final class R2ReceiptCloud implements ReceiptCloud {
  R2ReceiptCloud(this._client);

  final SupabaseClient _client;

  Future<Uri> _link(String op, String transactionId) async {
    final res = await _client.functions.invoke(
      'receipt-url',
      body: {'op': op, 'transactionId': transactionId},
    );
    return Uri.parse((res.data as Map)['url'] as String);
  }

  @override
  Future<void> upload(String transactionId, String path) async {
    final url = await _link('put', transactionId);
    final http = HttpClient();
    try {
      final request = await http.putUrl(url)
        ..headers.contentType = ContentType('image', 'jpeg');
      await request.addStream(File(path).openRead());
      final response = await request.close();
      await response.drain<void>();
      if (response.statusCode >= 300) {
        throw HttpException('Upload failed: ${response.statusCode}', uri: url);
      }
    } finally {
      http.close();
    }
  }

  @override
  Future<String> download(String transactionId) async {
    final url = await _link('get', transactionId);
    final http = HttpClient();
    try {
      final response = await (await http.getUrl(url)).close();
      if (response.statusCode >= 300) {
        throw HttpException(
          'Download failed: ${response.statusCode}',
          uri: url,
        );
      }
      final file = File(
        '${Directory.systemTemp.path}/receipt-$transactionId.jpg',
      );
      await response.pipe(file.openWrite());
      return file.path;
    } finally {
      http.close();
    }
  }
}
