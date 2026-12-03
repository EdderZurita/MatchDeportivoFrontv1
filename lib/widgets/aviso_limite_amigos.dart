import 'package:flutter/material.dart';
import '../screens/suscripcion_premium_screen.dart';
import '../theme/app_theme.dart';

/// Hoja que aparece al intentar agregar un amigo cuando la cuenta gratuita ya tiene 5.
Future<void> mostrarAvisoLimiteAmigos(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.premium,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.workspace_premium, color: AppColors.ink, size: 28),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Llegaste a tus 5 amigos',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Con la cuenta gratuita puedes tener hasta 5 amigos.',
                        style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'Con '),
                  TextSpan(text: 'Premium', style: TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' agregas amigos sin límite, creas partidos ilimitados y filtras por reputación.'),
                ],
              ),
              style: TextStyle(fontSize: 14, height: 1.35),
            ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.premium,
                foregroundColor: AppColors.ink,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              onPressed: () {
                Navigator.pop(sheetContext);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SuscripcionPremiumScreen()),
                );
              },
              child: const Text('Hazte Premium'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.muted,
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: () => Navigator.pop(sheetContext),
              child: const Text('Ahora no'),
            ),
          ],
        ),
      ),
    ),
  );
}
