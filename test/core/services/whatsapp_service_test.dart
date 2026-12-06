import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/core/services/whatsapp_service.dart';

void main() {
  test('normalizes local and international phone numbers', () {
    expect(normalizeWhatsAppPhone('555-123-456'), '34555123456');
    expect(normalizeWhatsAppPhone('+34 555 123 456'), '34555123456');
    expect(normalizeWhatsAppPhone('0034 555 123 456'), '34555123456');
    expect(normalizeWhatsAppPhone('+1 (555) 123-4567'), '15551234567');
    expect(normalizeWhatsAppPhone(''), '');
  });
}
