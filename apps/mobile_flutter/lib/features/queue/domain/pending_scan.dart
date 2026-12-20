/// A photo captured in server mode while the API was unreachable.
///
/// Client ids are generated at capture time and reused on every retry, so a
/// lost response never creates a duplicate observation on the server.
class PendingScan {
  const PendingScan({
    required this.id,
    required this.cropId,
    required this.createdAt,
    required this.imagePath,
    required this.observationId,
    required this.photoId,
    required this.idempotencyKey,
    this.lastError,
  });

  factory PendingScan.fromJson(Map<String, dynamic> json) => PendingScan(
        id: json['id'] as String,
        cropId: json['crop_id'] as String? ?? 'auto',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
        imagePath: json['image_path'] as String? ?? '',
        observationId: json['observation_id'] as String,
        photoId: json['photo_id'] as String,
        idempotencyKey: json['idempotency_key'] as String,
        lastError: json['last_error'] as String?,
      );

  final String id;
  final String cropId;
  final DateTime createdAt;
  final String imagePath;
  final String observationId;
  final String photoId;
  final String idempotencyKey;
  final String? lastError;

  PendingScan copyWith({String? lastError, bool clearError = false}) => PendingScan(
        id: id,
        cropId: cropId,
        createdAt: createdAt,
        imagePath: imagePath,
        observationId: observationId,
        photoId: photoId,
        idempotencyKey: idempotencyKey,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'crop_id': cropId,
        'created_at': createdAt.toIso8601String(),
        'image_path': imagePath,
        'observation_id': observationId,
        'photo_id': photoId,
        'idempotency_key': idempotencyKey,
        if (lastError != null) 'last_error': lastError,
      };
}
