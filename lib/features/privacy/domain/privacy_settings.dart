class PrivacySettings {
  const PrivacySettings({
    this.enabled = false,
    this.readDestroySeconds = 10,
    this.unreadDestroySeconds = 180,
  });

  final bool enabled;
  final int readDestroySeconds;
  final int unreadDestroySeconds;
  PrivacySettings copyWith({
    bool? enabled,
    int? readDestroySeconds,
    int? unreadDestroySeconds,
  }) {
    return PrivacySettings(
      enabled: enabled ?? this.enabled,
      readDestroySeconds: (readDestroySeconds ?? this.readDestroySeconds)
          .clamp(5, 60)
          .toInt(),
      unreadDestroySeconds: (unreadDestroySeconds ?? this.unreadDestroySeconds)
          .clamp(60, 300)
          .toInt(),
    );
  }
}
