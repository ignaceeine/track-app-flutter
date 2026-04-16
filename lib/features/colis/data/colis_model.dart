class ColisModel {
  final String id;
  final String trackingNumber;
  final String shippingMode;
  final double weight;
  final DateTime createdAt;

  const ColisModel({
    required this.id,
    required this.trackingNumber,
    required this.shippingMode,
    required this.weight,
    required this.createdAt,
  });

  factory ColisModel.fromMap(String id, Map<String, dynamic> data) {
    return ColisModel(
      id: id,
      trackingNumber: data['tracking_number'] as String? ?? '',
      shippingMode: data['shipping_mode'] as String? ?? '',
      weight: (data['weight'] as num?)?.toDouble() ?? 0.0,
      createdAt: data['created_at'] is DateTime
          ? data['created_at'] as DateTime
          : DateTime.tryParse(data['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'tracking_number': trackingNumber,
        'shipping_mode': shippingMode,
        'weight': weight,
      };
}
