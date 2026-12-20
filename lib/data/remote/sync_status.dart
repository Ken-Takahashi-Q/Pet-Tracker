/// Cloud backup state shown in Settings so the user can tell whether local
/// data has reached Firestore (important before reinstalling the app).
enum SyncPhase {
  /// Last push was acknowledged by the server and nothing changed since.
  synced,

  /// Local changes exist that the server has not acknowledged yet
  /// (debounce pending, offline, or waiting for retry).
  pending,

  /// A push is currently in flight.
  syncing,

  /// The last push failed (permission, auth not ready, ...). Retries run
  /// automatically with backoff.
  error,
}

class SyncStatus {
  const SyncStatus({
    this.phase = SyncPhase.pending,
    this.lastSyncedAt,
    this.lastError,
    this.unsyncablePets = 0,
  });

  final SyncPhase phase;
  final DateTime? lastSyncedAt;
  final String? lastError;

  /// Local pets that live in a household this user neither owns nor has
  /// registered as shared. They are never pushed, so they are not backed up.
  final int unsyncablePets;

  bool get isHealthy => phase == SyncPhase.synced && unsyncablePets == 0;

  SyncStatus copyWith({
    SyncPhase? phase,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
    bool clearLastSyncedAt = false,
    int? unsyncablePets,
  }) {
    return SyncStatus(
      phase: phase ?? this.phase,
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      lastError: clearError ? null : (lastError ?? this.lastError),
      unsyncablePets: unsyncablePets ?? this.unsyncablePets,
    );
  }
}
