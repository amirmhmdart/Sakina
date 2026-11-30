import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../services/account.dart';
import '../theme.dart';
import '../widgets/ico.dart';

/// Signs in with Google and, if a backup exists, offers to bring it back. Returns true when signed in.
Future<bool> signInFlow(BuildContext context) async {
  final hasBackup = await Account.I.signInWithGoogle();
  if (!context.mounted) return false;
  if (hasBackup == null) {
    final e = Account.I.error;
    if (e != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text(e, style: SK.t(13))));
    return false;
  }
  if (hasBackup) {
    final restore = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SK.plum,
        title: Text('لقينا سجلّك', style: SK.t(19)),
        content: Text('فيه نسخة محفوظة على حسابك (صلواتك، والختمة، ومكان ما وقفت، والمحفوظات). نرجّعها على الموبايل ده؟', style: SK.t(14, c: SK.text2, h: 1.6)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('خلّي اللي هنا', style: SK.t(14, c: SK.text2))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('رجّعها', style: SK.t(14, w: FontWeight.w600, c: SK.candle))),
        ],
      ),
    );
    if (restore == true) {
      await Account.I.restore();
    } else {
      await Account.I.backup();
    }
  } else {
    await Account.I.backup();
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('أهلًا ${Settings.I.name}، سجلّك بقى محفوظ على حسابك', style: SK.t(13))));
  }
  return true;
}

/// The "Continue with Google" button, in Sakina's pearl pill.
class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.onTap, this.busy = false});
  final VoidCallback onTap;
  final bool busy;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kGlassOn, foregroundColor: SK.pearl, side: const BorderSide(color: kGlassOnEdge), shape: const StadiumBorder()),
          onPressed: busy ? null : onTap,
          child: busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: SK.pearl))
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.3)), color: Colors.white),
                    child: Text('G', style: SK.t(14, w: FontWeight.w700, c: const Color(0xFF4285F4))),
                  ),
                  const SizedBox(width: 10),
                  Text('كمّل بحساب Google', style: SK.t(15.5, w: FontWeight.w500)),
                ]),
        ),
      );
}

/// Optional account (onboarding and profile). Everything works without it.
class AuthPanel extends StatelessWidget {
  const AuthPanel({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Account.I,
      builder: (_, _) => Column(crossAxisAlignment: CrossAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
        Text('حساب اختياري', textAlign: TextAlign.center, style: SK.t(28, w: FontWeight.w200)),
        const SizedBox(height: 10),
        Text('الحساب بس عشان سجلّك يتحفظ وينتقل معاك لأي موبايل.\nكل حاجة شغالة من غيره.', textAlign: TextAlign.center, style: SK.t(14, c: SK.text2, h: 1.7)),
        const SizedBox(height: 22),
        if (Account.I.ready)
          GoogleButton(
            busy: Account.I.busy,
            onTap: () async {
              if (await signInFlow(context)) onDone();
            },
          )
        else
          Text('الدخول محتاج إنترنت، تقدر تعمله بعدين من البروفايل', textAlign: TextAlign.center, style: SK.t(12.5, c: SK.text3)),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () async {
            Settings.I.guest = true;
            await Settings.I.save();
            onDone();
          },
          child: Text('كمّل من غير حساب', style: SK.t(15, w: FontWeight.w500, c: SK.lilacSoft)),
        ),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Ico('lock', size: 13, color: SK.text3),
          const SizedBox(width: 6),
          Text('من غير إعلانات، ومن غير بيع بيانات. أبدًا.', textAlign: TextAlign.center, style: SK.t(11.5, c: SK.text3)),
        ]),
      ]),
    );
  }
}
