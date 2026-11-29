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

/// [CloudAuth] with Supabase email and password. Supabase's "Confirm
/// signup" and "Reset password" emails must show the code ({{ .Token }}),
/// see docs/backend.md.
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

  Future<T> _guard<T>(Future<T> Function() step) async {
    try {
      return await step();
    } on AuthException catch (e) {
      throw CloudAuthException(friendlyMessage(e.code, e.statusCode));
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
    } on AuthException catch (e) {
      if (e.code == 'email_not_confirmed') {
        await _guard(() => resendConfirmation(email));
        throw const CloudAuthException(
          'Confirm your email first. We have sent you a new code.',
          unconfirmed: true,
        );
      }
      throw CloudAuthException(friendlyMessage(e.code, e.statusCode));
    }
  }

  @override
  Future<bool> signUp(String email, String password) => _guard(() async {
    final res = await _client.auth.signUp(email: email, password: password);
    return res.session != null;
  });

  @override
  Future<void> confirmSignUp(String email, String code) => _guard(
    () =>
        _client.auth.verifyOTP(email: email, token: code, type: OtpType.signup),
  );

  @override
  Future<void> resendConfirmation(String email) =>
      _guard(() => _client.auth.resend(type: OtpType.signup, email: email));

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _client.auth.resetPasswordForEmail(email));

  @override
  Future<void> resetPassword(String email, String code, String newPassword) =>
      _guard(() async {
        await _client.auth.verifyOTP(
          email: email,
          token: code,
          type: OtpType.recovery,
        );
        await _client.auth.updateUser(UserAttributes(password: newPassword));
      });

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> deleteAccount() async {
    await _client.functions.invoke('delete-account');
    await _client.auth.signOut();
  }

  /// What to tell the user for a Supabase Auth error code.
  static String friendlyMessage(String? code, String? status) => switch (code) {
    'invalid_credentials' => 'Wrong email or password.',
    'user_already_exists' || 'email_exists' =>
      'An account with this email already exists. Sign in instead.',
    'weak_password' =>
      'Choose a stronger password: at least 8 characters, with letters '
          'and numbers.',
    'same_password' => 'Choose a password you have not used before.',
    'otp_expired' ||
    'otp_invalid' => 'That code is wrong or has expired. Ask for a new one.',
    'email_address_invalid' ||
    'validation_failed' => 'Check the email address.',
    'over_email_send_rate_limit' ||
    'over_request_rate_limit' ||
    'over_sms_send_rate_limit' =>
      'Too many tries. Wait a minute, then try again.',
    'signup_disabled' => 'New accounts are not open right now.',
    _ when status == '429' => 'Too many tries. Wait a minute, then try again.',
    _ => 'Something went wrong. Check your connection and try again.',
  };
}

/// [ReceiptCloud] on Cloudflare R2, through short-lived links from the
/// `receipt-url` Edge Function (the R2 keys never reach the app).
final class R2ReceiptCloud implements ReceiptCloud {
  R2ReceiptCloud(this._client);

  final SupabaseClient _client;

  Future<Uri> _link(String op, String transactionId, {int? bytes}) async {
    final res = await _client.functions.invoke(
      'receipt-url',
      body: {'op': op, 'transactionId': transactionId, 'bytes': ?bytes},
    );
    return Uri.parse((res.data as Map)['url'] as String);
  }

  @override
  Future<void> upload(String transactionId, String path) async {
    final file = File(path);
    final bytes = await file.length();
    // The link is signed for exactly this size and type.
    final url = await _link('put', transactionId, bytes: bytes);
    final http = HttpClient();
    try {
      final request = await http.putUrl(url)
        ..headers.contentType = ContentType('image', 'jpeg')
        ..contentLength = bytes;
      await request.addStream(file.openRead());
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
