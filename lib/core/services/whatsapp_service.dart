import 'package:url_launcher/url_launcher.dart';

import 'dart:developer' as dev;

class WhatsAppService {
  Future<void> sendIndividualMessage(String phone, String message) async {
    final cleanPhone = normalizeWhatsAppPhone(phone);
    if (cleanPhone.isEmpty) {
      throw Exception('El teléfono no tiene un número válido.');
    }
    final uri = Uri.parse(
      'https://wa.me/$cleanPhone?text=${Uri.encodeComponent(message)}',
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      dev.log('Could not launch WhatsApp', name: 'WHATSAPP');
      throw Exception(
        'No se pudo abrir WhatsApp. Verifique si la aplicación está instalada.',
      );
    }
  }

  Future<void> sendBroadcastMessage(String message) async {
    final uri = Uri.parse(
      'whatsapp://send?text=${Uri.encodeComponent(message)}',
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      // Fallback simple si el esquema whatsapp:// falla
      final fallbackUri = Uri.parse(
        'https://wa.me/?text=${Uri.encodeComponent(message)}',
      );
      if (await canLaunchUrl(fallbackUri)) {
        await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
      } else {
        throw Exception('No se pudo abrir WhatsApp.');
      }
    }
  }
}

/// Normalizes a local Spanish number to the international digits used by
/// wa.me. `+34 555 123 456`, `0034...` and `555123456` all become
/// `34555123456`.
String normalizeWhatsAppPhone(
  String phone, {
  String defaultCountryCode = '34',
}) {
  var digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.startsWith('+')) {
    return digits.substring(1);
  }
  if (digits.startsWith('00')) {
    return digits.substring(2);
  }
  if (digits.length == 9) {
    return '$defaultCountryCode$digits';
  }
  return digits;
}
