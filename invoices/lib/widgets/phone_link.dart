import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../services/whatsapp_service.dart';
import '../utils/phone_format.dart';

/// A phone number that opens the contact's WhatsApp chat when tapped.
///
/// It sits inside tappable cards: the number takes its own tap, the rest of
/// the card keeps opening the card. With [enabled] false (a list that is
/// selecting) it is plain text and the tap falls through to the card.
class PhoneLink extends StatelessWidget {
  final String phone;
  final double fontSize;
  final bool enabled;

  const PhoneLink({
    super.key,
    required this.phone,
    this.fontSize = 13,
    this.enabled = true,
  });

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final error = await WhatsappService.openChat(phone);
    if (error != null) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Kon WhatsApp niet openen: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = PhonePairFormatter.format(phone);
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: fontSize,
        color: enabled ? AppTheme.primary : AppTheme.onSurfaceVariant(context),
        fontWeight: enabled ? FontWeight.w600 : null,
      ),
    );
    if (!enabled) return text;
    return Semantics(
      link: true,
      label: 'WhatsApp $label',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        // A little room around the digits, so the number is easier to hit
        // than its 13px of text.
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: text,
        ),
      ),
    );
  }
}
