enum JoinMethod {
  qr(label: 'QR', icon: '📷'),
  nfc(label: 'NFC', icon: '📡'),
  deeplink(label: 'Link', icon: '🔗');

  final String label;
  final String icon;
  const JoinMethod({required this.label, required this.icon});
}
