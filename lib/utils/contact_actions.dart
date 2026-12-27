import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_snack_bar.dart';

/// Real outbound actions: dial a phone number, open a WhatsApp chat and
/// hand text to the OS share sheet. Every action degrades to an error
/// snack bar when no app on the device can handle it — or when the phone
/// number is blank, in which case nothing is launched at all.
class ContactActions {
  ContactActions._();

  /// Dials [phone] through the device dialer (tel: deep link).
  ///
  /// Returns whether the dialer was launched. When [phone] is blank or
  /// carries no digits the method returns `false` without attempting a
  /// launch (an empty tel: link is not launchable) and shows the standard
  /// error snack bar.
  static Future<bool> call(BuildContext context, String phone) {
    final dialable = phone.replaceAll(' ', '');
    if (!dialable.contains(RegExp(r'[0-9]'))) {
      _showLaunchError(context);
      return Future.value(false);
    }
    return _launch(context, Uri(scheme: 'tel', path: dialable));
  }

  /// Standard opening line for customer WhatsApp chats: names the customer
  /// and the garage so the message reads as coming from the workshop.
  static String greeting({
    required String customerName,
    required String garageName,
  }) => 'Hello $customerName, this is $garageName.';

  /// Opens a WhatsApp chat with [phone] via the wa.me web link, optionally
  /// pre-filling the first [message].
  ///
  /// Returns whether the chat was opened. When [phone] strips down to no
  /// digits the method returns `false` without attempting a launch (a bare
  /// wa.me link would open the WhatsApp home page, not a chat) and shows
  /// the standard error snack bar.
  static Future<bool> whatsapp(
    BuildContext context,
    String phone, {
    String message = '',
  }) async {
    final digits = _whatsAppDigits(phone);
    if (digits.isEmpty) {
      _showLaunchError(context);
      return false;
    }
    // The ?text= query is omitted entirely when there is no message.
    final uri = Uri.parse(
      message.isEmpty
          ? 'https://wa.me/$digits'
          : 'https://wa.me/$digits?text=${Uri.encodeComponent(message)}',
    );
    return _launch(context, uri);
  }

  /// WhatsApp needs the country code; a bare 10-digit Indian mobile would
  /// open the wrong chat (or none).
  static String _whatsAppDigits(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length == 10 ? '91$digits' : digits;
  }

  /// Handled by MainActivity.kt.
  static const _whatsAppChannel = MethodChannel('com.nexory.garage/whatsapp');

  /// Sends [pdf] to [phone] on WhatsApp with [message] as its caption.
  ///
  /// wa.me links carry text only, so how the file gets there depends on the
  /// platform: Android opens the customer's chat with the PDF attached. iOS
  /// has no way to hand a file to one chat, so the share sheet opens and the
  /// user picks WhatsApp. Browsers can do neither: the PDF is downloaded and
  /// the chat opens for it to be attached by hand.
  static Future<void> whatsappPdf(
    BuildContext context,
    String phone, {
    required Uint8List pdf,
    required String fileName,
    required String message,
  }) async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.linux) {
      final saved = await _savePdf(context, pdf, fileName);
      if (!saved || !context.mounted) return;
      final opened = await whatsapp(context, phone, message: message);
      if (!opened || !context.mounted) return;
      showAppSnackBar(context, '$fileName downloaded. Attach it in the chat.');
      return;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final sent = await _whatsAppChannel.invokeMethod<bool>('sendPdf', {
          'phone': _whatsAppDigits(phone),
          'message': message,
          'fileName': fileName,
          'bytes': pdf,
        });
        if (sent ?? false) return;
      } on PlatformException catch (_) {
        // Fall through to the share sheet.
      }
      // WhatsApp is not installed: any other app will do.
      if (!context.mounted) return;
    }
    await sharePdf(context, pdf: pdf, fileName: fileName, message: message);
  }

  /// Opens the OS share sheet with [pdf] attached.
  static Future<void> sharePdf(
    BuildContext context, {
    required Uint8List pdf,
    required String fileName,
    required String message,
  }) async {
    // iPads anchor the share popover to a rectangle and refuse to open
    // without one.
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          title: fileName,
          text: message,
          files: [XFile.fromData(pdf, mimeType: 'application/pdf')],
          fileNameOverrides: [fileName],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Could not open the share sheet',
          type: SnackBarType.error,
        );
      }
    }
  }

  /// Saves [pdf] to the device: a "save to" dialog on phones and desktops, a
  /// normal download in the browser.
  static Future<void> downloadPdf(
    BuildContext context, {
    required Uint8List pdf,
    required String fileName,
  }) async {
    final saved = await _savePdf(context, pdf, fileName);
    if (!saved || !context.mounted) return;
    showAppSnackBar(
      context,
      kIsWeb ? '$fileName downloaded' : '$fileName saved',
      type: SnackBarType.success,
    );
  }

  /// False when the user backed out of the dialog or saving failed (which
  /// shows its own error).
  static Future<bool> _savePdf(
    BuildContext context,
    Uint8List pdf,
    String fileName,
  ) async {
    try {
      final uri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: pdf,
        mimeType: 'application/pdf',
      );
      // A browser download reports nothing back.
      return kIsWeb || uri != null;
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Could not save the PDF. Please try again.',
          type: SnackBarType.error,
        );
      }
      return false;
    }
  }

  /// Opens the OS share sheet with [title] and [text].
  static Future<void> shareText(
    BuildContext context, {
    required String title,
    required String text,
  }) async {
    try {
      await SharePlus.instance.share(ShareParams(title: title, text: text));
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Could not open the share sheet',
          type: SnackBarType.error,
        );
      }
    }
  }

  /// Opens the mail app with a pre-filled account deletion request to
  /// support, the same request the website's delete-account page sends.
  static Future<bool> requestAccountDeletion(
    BuildContext context, {
    required String email,
    String? garageName,
  }) {
    final body = [
      'Please delete my NT Garage account.',
      '',
      'Sign-in email: $email',
      'Garage name: ${garageName ?? '-'}',
    ].join('\n');
    final uri = Uri(
      scheme: 'mailto',
      path: 'support@nexorytechnologies.com',
      query:
          'subject=${Uri.encodeComponent('Account deletion request: $email')}'
          '&body=${Uri.encodeComponent(body)}',
    );
    return _launch(context, uri);
  }

  /// Launches [uri] in an external app, returning whether it launched and
  /// showing an error snack bar when the launch fails or nothing on the
  /// device can handle the link.
  static Future<bool> _launch(BuildContext context, Uri uri) async {
    // catchError folds launch failures (no handler app, platform errors)
    // into a plain `false` so both failure modes share one snack bar branch.
    final ok = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    ).catchError((_) => false);
    if (!context.mounted) return false;
    if (!ok) _showLaunchError(context);
    return ok;
  }

  static void _showLaunchError(BuildContext context) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'No app found to handle this action',
        type: SnackBarType.error,
      );
    }
  }
}
