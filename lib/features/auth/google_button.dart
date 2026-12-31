import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../data/api_client.dart';
import 'contracts.dart';

const _path = '/auth/google/device';
const _iosId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
final _googleClient = FutureProvider<String?>((ref) async {
  if (defaultTargetPlatform != TargetPlatform.android &&
      !(defaultTargetPlatform == TargetPlatform.iOS && _iosId.isNotEmpty)) {
    return null;
  }
  final config = await ref.watch(apiClientProvider).account.getJson(_path);
  return config['clientId'] as String?;
});

class GoogleButton extends ConsumerStatefulWidget {
  const GoogleButton({super.key, required this.disabled, this.plan, this.company});
  final bool disabled;
  final String? plan;
  final TextEditingController? company;
  @override
  ConsumerState<GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends ConsumerState<GoogleButton> {
  static Future<void>? init;
  bool busy = false;
  Future<String?> _prompt(Tr t, bool link, String email) {
    String value = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          link ? t('Google-Konto verknüpfen', 'Link Google account') : t('Zwei-Faktor-Anmeldung', 'Two-factor sign-in'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(email),
            TextField(
              autofocus: true,
              obscureText: link,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: link
                    ? t('Bisheriges Passwort', 'Current password')
                    : t('App- oder Wiederherstellungscode', 'Authenticator or recovery code'),
              ),
              onChanged: (v) => value = v,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('Abbrechen', 'Cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, value),
            child: Text(link ? t('Verknüpfen', 'Link account') : t('Bestätigen', 'Confirm')),
          ),
        ],
      ),
    );
  }

  Future<void> _signIn(String clientId) async {
    final api = ref.read(apiClientProvider);
    final t = Tr.of(context);
    final company = widget.company?.text.trim();
    if (company != null && company.isEmpty) {
      showSnack(context, t('Bitte Unternehmensnamen eingeben.', 'Enter your company name.'));
      return;
    }
    setState(() => busy = true);
    try {
      final google = GoogleSignIn.instance;
      await (init ??= google.initialize(serverClientId: clientId, clientId: _iosId.isEmpty ? null : _iosId));
      if (!mounted) return;
      final user = await google.authenticate();
      if (!mounted) return;
      final body = <String, dynamic>{'idToken': user.authentication.idToken};
      while (mounted) {
        try {
          await api.account.postJson(_path, body);
          if (!mounted) return;
          api.selectedPlan = widget.plan;
          await ref.read(sessionProvider.notifier).refresh();
          return;
        } on ApiException catch (e) {
          if (!mounted) return;
          if (e.code == 'GOOGLE_REGISTRATION_REQUIRED' && company == null) {
            showSnack(
              context,
              t('Bitte zuerst Paket und Firma wählen.', 'Choose a plan and enter your company first.'),
            );
            context.go('/register');
            return;
          }
          if (e.code == 'GOOGLE_REGISTRATION_REQUIRED' && body['signup'] == null) {
            final terms = await reviewContracts(context, api);
            if (terms == null) return;
            body.addAll({...terms, 'country': 'DE', 'companyName': company, 'signup': true, 'legalAccepted': true});
          } else if (['GOOGLE_LINK_PASSWORD_REQUIRED', 'MFA_REQUIRED'].contains(e.code)) {
            final link = e.code == 'GOOGLE_LINK_PASSWORD_REQUIRED';
            if (body.containsKey(link ? 'password' : 'code')) rethrow;
            final value = await _prompt(t, link, user.email);
            if (value == null || value.isEmpty) return;
            if (link) {
              body['link'] = true;
              body['password'] = value;
            } else {
              body['code'] = value.trim();
            }
          } else {
            rethrow;
          }
        }
      }
    } on GoogleSignInException catch (e) {
      if (mounted && e.code != GoogleSignInExceptionCode.canceled) {
        showSnack(context, t('Google-Anmeldung nicht verfügbar.', 'Google sign-in unavailable.'));
      }
    } catch (e) {
      if (mounted) showSnack(context, errorMessage(t, e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = ref.watch(_googleClient).value;
    if (id == null || id.isEmpty) return const SizedBox.shrink();
    final t = trOf(ref);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: OutlinedButton(
        onPressed: busy || widget.disabled ? null : () => _signIn(id),
        child: Text(busy ? t('Bitte warten …', 'Please wait…') : t('Mit Google fortfahren', 'Continue with Google')),
      ),
    );
  }
}
