import 'package:equatable/equatable.dart';

/// You or a friend, as others see you: a name and a friend code.
final class SocialProfile extends Equatable {
  const SocialProfile({
    required this.id,
    required this.name,
    required this.code,
    this.lastSeen,
    this.avatarVersion = 0,
  });

  final String id;
  final String name;

  /// The 8-character code friends type to add you.
  final String code;

  /// When they last opened Tilly, for "Active 3 h ago".
  final DateTime? lastSeen;

  /// 0: no picture (or hidden by their privacy setting); otherwise it
  /// changes whenever they change their picture.
  final int avatarVersion;

  bool get hasAvatar => avatarVersion > 0;

  @override
  List<Object?> get props => [id, name, code, lastSeen, avatarVersion];
}

enum FriendStatus { accepted, sent, received }

final class Friend extends Equatable {
  const Friend({required this.profile, required this.status});

  final SocialProfile profile;
  final FriendStatus status;

  @override
  List<Object?> get props => [profile, status];
}

enum MemberStatus { invited, accepted, declined }

enum SplitMode { equal, wheel }

enum SplitStatus { open, spun, settled, cancelled }

final class SplitMember extends Equatable {
  const SplitMember({
    required this.userId,
    required this.name,
    required this.shareMinor,
    required this.status,
  });

  final String userId;
  final String name;
  final int shareMinor;
  final MemberStatus status;

  @override
  List<Object?> get props => [userId, name, shareMinor, status];
}

/// A bill shared with friends.
final class SharedBill extends Equatable {
  const SharedBill({
    required this.id,
    required this.createdBy,
    required this.title,
    required this.totalMinor,
    required this.currency,
    required this.occurredAt,
    required this.mode,
    required this.status,
    required this.members,
    this.payerId,
  });

  final String id;
  final String createdBy;
  final String title;
  final int totalMinor;
  final String currency;
  final DateTime occurredAt;
  final SplitMode mode;
  final SplitStatus status;
  final List<SplitMember> members;

  /// Who pays: the creator for an equal bill, the wheel's pick otherwise.
  final String? payerId;

  SplitMember? memberOf(String userId) =>
      members.where((m) => m.userId == userId).firstOrNull;

  bool get everyoneAnswered =>
      members.every((m) => m.status != MemberStatus.invited);

  List<SplitMember> get inMembers =>
      members.where((m) => m.status == MemberStatus.accepted).toList();

  @override
  List<Object?> get props => [
    id,
    createdBy,
    title,
    totalMinor,
    currency,
    occurredAt,
    mode,
    status,
    members,
    payerId,
  ];
}

final class ChallengeMember extends Equatable {
  const ChallengeMember({
    required this.userId,
    required this.name,
    required this.status,
    required this.progress,
  });

  final String userId;
  final String name;
  final MemberStatus status;

  /// Saved this month, as a percent of income. Never an amount.
  final double progress;

  @override
  List<Object?> get props => [userId, name, status, progress];
}

/// "Save 10% this month" with friends; the board shows percentages only.
final class SavingsChallenge extends Equatable {
  const SavingsChallenge({
    required this.id,
    required this.name,
    required this.targetPercent,
    required this.month,
    required this.members,
  });

  final String id;
  final String name;
  final int targetPercent;
  final DateTime month;
  final List<ChallengeMember> members;

  /// Members who joined, best first.
  List<ChallengeMember> get board =>
      members.where((m) => m.status == MemberStatus.accepted).toList()
        ..sort((a, b) => b.progress.compareTo(a.progress));

  @override
  List<Object?> get props => [id, name, targetPercent, month, members];
}

final class SocialException implements Exception {
  const SocialException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Friends, shared bills and challenges on Tilly's server.
/// "Online now", "Active 3 h ago", "Active 2 days ago".
String lastSeenLabel(DateTime? seen, DateTime now) {
  if (seen == null) return 'Not seen yet';
  final d = now.difference(seen);
  if (d.inMinutes < 5) return 'Online now';
  if (d.inMinutes < 60) return 'Active ${d.inMinutes} min ago';
  if (d.inHours < 24) return 'Active ${d.inHours} h ago';
  if (d.inDays == 1) return 'Active yesterday';
  if (d.inDays < 30) return 'Active ${d.inDays} days ago';
  return 'Active over a month ago';
}

/// Who sees your last-online time and profile picture. It works both ways:
/// you see theirs only if you would show them yours.
enum ShareWith { everyone, selected, nobody }

final class PrivacySettings extends Equatable {
  const PrivacySettings({
    this.visibility = ShareWith.everyone,
    this.viewers = const {},
  });

  final ShareWith visibility;

  /// For [ShareWith.selected]: the friends who may see.
  final Set<String> viewers;

  @override
  List<Object?> get props => [visibility, viewers];
}

abstract interface class SocialRepository {
  Future<PrivacySettings> privacy();
  Future<void> setPrivacy(PrivacySettings settings);

  /// Uploads your picture (a JPEG); returns its new version.
  Future<int> setAvatar(List<int> jpeg);
  Future<void> removeAvatar();

  /// Signed links to the pictures of [profiles] you may see.
  Future<Map<String, String>> avatarUrls(Iterable<SocialProfile> profiles);

  /// Records that the signed-in user is using Tilly now.
  Future<void> touch();

  /// Friends' notifications go to this phone (for the signed-in user).
  Future<void> registerPushToken(String token);
  Future<void> unregisterPushToken(String token);

  /// Delivers the notifications your own recent actions queued (the server
  /// decides who hears what).
  Future<void> sendPush();

  /// Your invite link's token (the same one for a while).
  Future<String> createInvite();

  /// Makes you friends with whoever sent [token]; returns their name.
  Future<String> acceptInvite(String token);

  /// The signed-in user's profile, or null before they choose a name.
  Future<SocialProfile?> me();
  Future<SocialProfile> setName(String name);

  /// "accepted" (they had asked you) or "pending".
  Future<String> addFriend(String code);
  Future<void> respondFriend(String userId, {required bool accept});
  Future<List<Friend>> friends();

  Future<List<SharedBill>> bills();
  Future<String> createBill({
    required String title,
    required int totalMinor,
    required String currency,
    required DateTime occurredAt,
    required SplitMode mode,
    required List<String> friendIds,
  });
  Future<void> respondBill(String billId, {required bool accept});

  /// The wheel's pick (server-chosen).
  Future<String> spin(String billId);
  Future<void> respondPayer(String billId, {required bool accept});
  Future<void> cancelBill(String billId);

  Future<List<SavingsChallenge>> challenges();
  Future<String> createChallenge({
    required String name,
    required int targetPercent,
    required List<String> friendIds,
  });
  Future<void> respondChallenge(String id, {required bool accept});
  Future<void> reportProgress(String id, double percent);
}
