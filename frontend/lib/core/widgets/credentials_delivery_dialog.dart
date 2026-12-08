import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

/// Callback to edit email/password and resend the credentials email.
/// Should return a map with keys:
/// `email_sent` (bool), `email_error` (String?), `email` (String?),
/// `temp_password` (String?), `error` (String? if API failed).
typedef CredentialsResendCallback = Future<Map<String, dynamic>> Function(
  String updatedEmail,
  String? customPassword,
);

Future<void> showCredentialsDeliveryDialog({
  required BuildContext context,
  required String title,
  required String roleLabel,
  required String recipientName,
  required String email,
  required String tempPassword,
  required bool emailSent,
  String emailError = '',
  String companyName = '',
  String username = '',
  String loginUrl = 'https://totaldesk.app',
  CredentialsResendCallback? onResend,
}) {
  String currentEmail = email;
  String currentPassword = tempPassword;
  bool currentSent = emailSent;
  String currentError = emailError;

  bool showEditPanel = !emailSent && onResend != null;
  bool isResending = false;
  String? resendFeedback;

  final emailCtrl = TextEditingController(text: email);
  final passwordCtrl = TextEditingController();

  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDlgState) {
        final copyPayload = [
          'Total Desk Login Credentials',
          if (companyName.isNotEmpty) 'Company: $companyName',
          'Role: $roleLabel',
          'Name: $recipientName',
          'Email: $currentEmail',
          if (username.isNotEmpty) 'Username: $username',
          'Temporary Password: $currentPassword',
          'Login URL: $loginUrl',
        ].join('\n');

        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: currentSent
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          currentSent
                              ? Icons.mark_email_read_rounded
                              : Icons.warning_amber_rounded,
                          color: currentSent
                              ? const Color(0xFF15803D)
                              : const Color(0xFFB45309),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: GoogleFonts.inter(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              '$recipientName • $roleLabel',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Email Delivery Status Banner
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: currentSent
                          ? const Color(0xFFF0FDF4)
                          : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: currentSent
                            ? const Color(0xFFBBF7D0)
                            : const Color(0xFFFECACA),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          currentSent
                              ? 'Credentials emailed to $currentEmail'
                              : 'Email delivery failed for $currentEmail',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: currentSent
                                ? const Color(0xFF166534)
                                : const Color(0xFF991B1B),
                          ),
                        ),
                        if (!currentSent) ...[
                          const SizedBox(height: 4),
                          Text(
                            currentError.isNotEmpty
                                ? 'Reason: $currentError\nYou can copy the credentials below or edit the email/password and resend.'
                                : 'You can copy the credentials below to share manually, or edit the email/password and resend.',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFFB91C1C),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Credentials Box
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (companyName.isNotEmpty) ...[
                          _credRow('Company', companyName),
                          const Divider(height: 16),
                        ],
                        _credRow('Login Email', currentEmail),
                        if (username.isNotEmpty) ...[
                          const Divider(height: 16),
                          _credRow('Username', username),
                        ],
                        const Divider(height: 16),
                        _credRow('Temporary Password', currentPassword,
                            mono: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.copy_rounded, size: 17),
                          label: const Text('Copy Credentials'),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: copyPayload));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content:
                                    Text('Credentials copied to clipboard.'),
                              ),
                            );
                          },
                        ),
                      ),
                      if (onResend != null) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.edit_rounded, size: 17),
                            label: Text(
                                showEditPanel ? 'Hide Edit' : 'Edit & Resend'),
                            onPressed: () => setDlgState(
                                () => showEditPanel = !showEditPanel),
                          ),
                        ),
                      ],
                    ],
                  ),

                  if (showEditPanel && onResend != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Edit Email / Password & Resend',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Recipient Email',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: passwordCtrl,
                            decoration: const InputDecoration(
                              labelText:
                                  'New Password (leave blank to auto-generate)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                          if (resendFeedback != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              resendFeedback!,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: const Color(0xFFB91C1C),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            icon: isResending
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, size: 17),
                            label: Text(isResending
                                ? 'Sending...'
                                : 'Update & Resend Email'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: isResending
                                ? null
                                : () async {
                                    final newEmail = emailCtrl.text.trim();
                                    if (newEmail.isEmpty ||
                                        !newEmail.contains('@')) {
                                      setDlgState(() => resendFeedback =
                                          'Please enter a valid email address.');
                                      return;
                                    }
                                    setDlgState(() {
                                      isResending = true;
                                      resendFeedback = null;
                                    });
                                    final customPwd =
                                        passwordCtrl.text.trim();
                                    final res = await onResend(
                                      newEmail,
                                      customPwd.isNotEmpty ? customPwd : null,
                                    );
                                    setDlgState(() {
                                      isResending = false;
                                      if (res['error'] != null &&
                                          res['temp_password'] == null) {
                                        resendFeedback =
                                            res['error'].toString();
                                      } else {
                                        currentEmail =
                                            res['email']?.toString() ??
                                                res['admin_email']?.toString() ??
                                                newEmail;
                                        currentPassword =
                                            res['temp_password']?.toString() ??
                                                currentPassword;
                                        currentSent =
                                            res['email_sent'] == true;
                                        currentError =
                                            res['email_error']?.toString() ??
                                                '';
                                        passwordCtrl.clear();
                                        if (currentSent) {
                                          showEditPanel = false;
                                        }
                                      }
                                    });
                                  },
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

Widget _credRow(String label, String value, {bool mono = false}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 135,
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
      ),
      Expanded(
        child: SelectableText(
          value,
          style: mono
              ? GoogleFonts.robotoMono(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF2563EB),
                )
              : GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
        ),
      ),
    ],
  );
}
