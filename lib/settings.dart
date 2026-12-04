import 'package:material_ui/material_ui.dart';

import 'legal_document.dart';
import 'model.dart';
import 'store.dart';
import 'ui.dart';

const _website = 'https://hsrapps.com/laborbook/';
const _supportSubtitle = 'Chat with us. We usually reply within minutes.';
const _aboutDescription =
    'Daily Attendance is a comprehensive staff management app designed to help you track attendance, manage payments, and maintain records efficiently.';

enum _HelpAction { chat, subscription, deleteAccount }

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.store,
    required this.onSignOut,
    required this.onOpenTrialOffer,
  });
  final BookStore store;
  final VoidCallback onSignOut;
  final VoidCallback onOpenTrialOffer;

  void push(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _language(BuildContext context) async {
    final value = await sheet<String>(
      context,
      LanguagePicker(current: store.preference('language', 'en')),
      padding: const EdgeInsets.fromLTRB(32, 11, 32, 24),
    );
    if (value != null) await store.setPreference('language', value);
  }

  Future<void> _help(BuildContext context) async {
    final action = await sheet<_HelpAction>(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Row(
              children: [
                const Icon(Icons.help_outline, color: blue, size: 22),
                const SizedBox(width: 14),
                title(context.tr('Need Help?'), size: 20, color: ink),
              ],
            ),
          ),
          const Divider(height: 1),
          _HelpRow(
            heading: 'Help chat',
            subtitle: _supportSubtitle,
            icon: Icons.support_agent,
            onTap: () => Navigator.pop(context, _HelpAction.chat),
          ),
          const Divider(height: 1, indent: 56, endIndent: 16),
          _HelpRow(
            heading: 'Manage Subscription',
            subtitle: 'View and manage your plan',
            icon: Icons.workspace_premium_outlined,
            onTap: () => Navigator.pop(context, _HelpAction.subscription),
          ),
          const Divider(height: 1, indent: 56, endIndent: 16),
          _HelpRow(
            heading: 'Delete Account',
            subtitle: 'Permanently delete your account and data',
            icon: Icons.delete_forever,
            accent: red,
            onTap: () => Navigator.pop(context, _HelpAction.deleteAccount),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(0, 11, 0, 16),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case _HelpAction.chat:
        push(context, const HelpPage());
      case _HelpAction.subscription:
        push(context, const _SubscriptionSettings());
      case _HelpAction.deleteAccount:
        notice(
          context,
          'Account deletion is unavailable in this preview.',
          floating: true,
        );
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
    children: [
      Center(
        child: CircleAvatar(
          radius: 32,
          backgroundColor: blue.withValues(alpha: .10),
          child: const Icon(Icons.person, size: 32, color: blue),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        appName,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 18,
          height: 1.45,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        context.tr('Staff Management Account'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: muted, fontSize: 14, height: 1.43),
      ),
      const SizedBox(height: 24),
      _PremiumCard(onTap: onOpenTrialOffer),
      const SizedBox(height: 24),
      title(context.tr('Referral'), size: 16),
      const SizedBox(height: 12),
      SettingCard(
        'Refer & Earn',
        'Earn free subscription days',
        Icons.card_giftcard,
        () => push(context, const ReferralPage()),
        accent: green,
      ),
      const SizedBox(height: 12),
      title(context.tr('General'), size: 16),
      const SizedBox(height: 12),
      SettingCard(
        'Backup & Sync',
        'Manage data synchronization',
        Icons.cloud_upload_outlined,
        () => push(context, BackupPage(store: store)),
        accent: lightBlue,
      ),
      SettingCard(
        'Language',
        languages[store.preference('language', 'en')]?.$2 ?? 'English',
        Icons.language,
        () => _language(context),
        accent: green,
      ),
      const SizedBox(height: 12),
      title(context.tr('App Info'), size: 16),
      const SizedBox(height: 12),
      SettingCard(
        LegalDocument.privacy.title,
        'Read our privacy policy',
        Icons.privacy_tip,
        () => push(
          context,
          const LegalDocumentPage(document: LegalDocument.privacy),
        ),
        accent: purple,
      ),
      SettingCard(
        LegalDocument.terms.title,
        'Read our terms of service',
        Icons.description,
        () => push(
          context,
          const LegalDocumentPage(document: LegalDocument.terms),
        ),
        accent: Colors.teal,
      ),
      SettingCard(
        'Help chat',
        _supportSubtitle,
        Icons.support_agent,
        () => push(context, const HelpPage()),
      ),
      SettingCard(
        'Need Help?',
        "We're here to help you",
        Icons.help_outline,
        () => _help(context),
        accent: orange,
      ),
      SettingCard(
        'About',
        'Version: 1.0.0+1',
        Icons.info,
        () => showDialog<void>(
          context: context,
          barrierColor: Colors.black54,
          builder: (context) => AlertDialog(
            title: Text(
              context
                  .tr('About Daily Attendance')
                  .replaceFirst('Daily Attendance', appName),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context
                      .tr(_aboutDescription)
                      .replaceFirst('Daily Attendance', appName),
                ),
                const SizedBox(height: 12),
                Text(context.tr('Powered by HSR Energy Private Limited')),
                const SizedBox(height: 16),
                Text(context.tr('Version: 1.0.0+1')),
                const SizedBox(height: 4),
                Text(context.tr('Developed with ❤️ for staff management')),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.tr('OK')),
              ),
            ],
          ),
        ),
        accent: Colors.indigo,
      ),
      const SizedBox(height: 12),
      BookButton('Logout', onSignOut, color: red, icon: Icons.logout),
      const SizedBox(height: 24),
      Center(
        child: Image.asset(
          'assets/safe_n_secure.png',
          width: 64,
          height: 64,
          semanticLabel: context.tr('100% safe and secure'),
        ),
      ),
    ],
  );
}

class _HelpRow extends StatelessWidget {
  const _HelpRow({
    required this.heading,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.accent = blue,
  });

  final String heading, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    leading: Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(icon, size: 22, color: accent),
    ),
    title: Text(
      context.tr(heading),
      style: TextStyle(fontSize: 16, color: accent == red ? red : ink),
    ),
    subtitle: Text(
      context.tr(subtitle),
      style: const TextStyle(fontSize: 14, color: Color(0xff4b515a)),
    ),
    trailing: const Icon(Icons.chevron_right, color: Colors.black26),
    onTap: onTap,
  );
}

class _PremiumCard extends StatelessWidget {
  const _PremiumCard({this.onTap, this.details = false});

  final VoidCallback? onTap;
  final bool details;

  static const benefits = [
    (Icons.event_available, 'Quick Attendance'),
    (Icons.account_balance_wallet, 'Daily Cashbook'),
    (Icons.people_outline, 'Staff Records'),
    (Icons.edit_note, 'Easy Edits Anytime'),
  ];

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 2,
    shadowColor: const Color(0x08000000),
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: blue.withValues(alpha: .20)),
      borderRadius: BorderRadius.circular(16),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, color: blue, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: title(
                    context.tr('Premium Plan'),
                    color: ink,
                    size: 17,
                  ),
                ),
                Text(
                  context.tr('Trial'),
                  style: const TextStyle(
                    color: orange,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (details) ...[
              const SizedBox(height: 4),
              Text(
                context.tr('View benefits below'),
                style: const TextStyle(color: muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              _property(context, 'Next Renewal', '—'),
              const SizedBox(height: 7),
              _property(context, 'Price', '₹199/month'),
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(child: Divider(color: Color(0xffdedede))),
                  const SizedBox(width: 12),
                  Text(
                    context.tr('Premium Benefits'),
                    style: const TextStyle(
                      color: Color(0xff616161),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(child: Divider(color: Color(0xffdedede))),
                ],
              ),
            ] else ...[
              const SizedBox(height: 12),
              const Divider(color: Color(0xffdedede), height: 1),
            ],
            SizedBox(height: details ? 16 : 18),
            Row(
              children: [
                for (final (icon, label) in benefits)
                  Expanded(
                    child: Column(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: blue.withValues(alpha: .3),
                            ),
                          ),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(icon, color: blue, size: 20),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.tr(label),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _property(BuildContext context, String name, String value) => Row(
    children: [
      Expanded(
        child: Text(
          context.tr(name),
          style: const TextStyle(color: muted, fontSize: 14),
        ),
      ),
      Text(
        value,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

class _SubscriptionSettings extends StatelessWidget {
  const _SubscriptionSettings();

  static const _inclusions = [
    'Unlimited staff tracking',
    'Daily cashbook & expenses',
    'PDF reports & sharing',
    'Automatic cloud backup',
    'Multi-account support',
  ];
  static const _questions = [
    (
      'How does the free trial work?',
      'You get full access to all premium features during the trial period. No charges until the trial ends.',
    ),
    (
      'How do I cancel my subscription?',
      'Go to Settings > Need Help > Manage Subscription and tap Cancel Subscription. You can also cancel from your UPI app.',
    ),
    (
      'Will I be charged after the trial?',
      'Yes, your subscription will auto-renew via UPI AutoPay after the trial period. You can cancel anytime before renewal.',
    ),
    (
      'Is my payment secure?',
      'Yes, all payments are processed securely through UPI AutoPay. We never store your bank details.',
    ),
    (
      'Can I get a refund?',
      'If you cancel within the trial period, no charges apply. For paid subscriptions, the refund policy applies as per our terms.',
    ),
    (
      'What features are included in Premium?',
      'Premium includes unlimited staff tracking, daily cashbook, PDF reports, cloud backup, and multi-account support.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      titleSpacing: 16,
      title: Text(
        context.tr('Subscription settings'),
        style: const TextStyle(fontSize: 20),
      ),
    ),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _PremiumCard(details: true),
          const SizedBox(height: 24),
          title(context.tr("What's included in Premium"), color: ink, size: 16),
          const SizedBox(height: 14),
          _panel(
            Column(
              children: [
                const SizedBox(height: 8),
                for (final benefit in _inclusions)
                  SizedBox(
                    height: 40,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle,
                          color: Color(0xff148553),
                          size: 18,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            context.tr(benefit),
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          const SizedBox(height: 24),
          title(context.tr('Help and Support'), color: ink, size: 16),
          const SizedBox(height: 14),
          _panel(
            Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.support_agent, size: 21),
                  title: Text(context.tr('Help chat')),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: Colors.black26,
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const HelpPage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('Cancel Plan')),
                  onTap: () => notice(
                    context,
                    'Payments are unavailable in this preview.',
                    floating: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          title(context.tr('Frequently Asked Questions'), color: ink, size: 16),
          const SizedBox(height: 14),
          _panel(
            Column(
              children: [
                for (final (index, (question, answer)) in _questions.indexed)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 12),
                    expandedAlignment: Alignment.centerLeft,
                    leading: Text(
                      'Q${index + 1}.',
                      style: const TextStyle(
                        color: Colors.black38,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    title: Text(context.tr(question)),
                    children: [Text(context.tr(answer))],
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _panel(Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: panel(radius: 12),
    child: child,
  );
}

class SettingCard extends StatelessWidget {
  const SettingCard(
    this.heading,
    this.subtitle,
    this.icon,
    this.action, {
    super.key,
    this.accent = blue,
    this.trailing,
    this.embedded = false,
  });
  final String heading, subtitle;
  final IconData icon;
  final VoidCallback? action;
  final Color accent;
  final Widget? trailing;
  final bool embedded;
  @override
  Widget build(BuildContext context) => Padding(
    padding: embedded ? EdgeInsets.zero : const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Colors.white,
      elevation: embedded ? 0 : 1,
      shadowColor: const Color(0x10000000),
      borderRadius: embedded ? null : BorderRadius.circular(14),
      child: InkWell(
        onTap: action,
        borderRadius: embedded ? null : BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 20, color: accent),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(heading),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr(subtitle),
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
                if (trailing != null)
                  trailing!
                else if (action != null)
                  const Icon(
                    Icons.chevron_right,
                    color: Color(0xffa3a3a3),
                    size: 19,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class LanguagePicker extends StatefulWidget {
  const LanguagePicker({super.key, required this.current});
  final String current;
  @override
  State<LanguagePicker> createState() => _LanguagePickerState();
}

class _LanguagePickerState extends State<LanguagePicker> {
  late String selected = widget.current;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 12),
      Center(child: title(context.tr('Change Language'), color: ink)),
      const SizedBox(height: 32),
      LayoutBuilder(
        builder: (context, box) => Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final item in languages.entries)
              InkWell(
                onTap: () => setState(() => selected = item.key),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: (box.maxWidth - 24) / 3,
                  height: 96,
                  decoration: BoxDecoration(
                    color: selected == item.key
                        ? pale
                        : const Color(0xfff2f2f2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected == item.key ? blue : Colors.black12,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      title(
                        item.value.$1,
                        size: 16,
                        color: selected == item.key ? blue : ink,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.value.$2,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: selected == item.key ? blue : ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      Text(
        context.tr('More languages will be added soon'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: muted, fontSize: 12),
      ),
      const SizedBox(height: 8),
      BookButton(
        'Confirm',
        () => Navigator.pop(context, selected),
        height: 56,
        radius: 18,
      ),
    ],
  );
}

class ReferralPage extends StatelessWidget {
  const ReferralPage({super.key});
  static const _steps = [
    (
      'Share Your Link',
      'Send your referral link to friends by SMS or any messaging app',
    ),
    ('Friend Signs Up', 'Your friend downloads the app and creates an account'),
    ('Friend Subscribes', 'When they purchase premium subscription'),
    ('You Earn Rewards', 'Get 30 days free subscription added to your account'),
  ];
  Future<void> invite(BuildContext context) async {
    try {
      await NativeActions.shareText(
        'Daily Attendance — Staff, payroll and cashbook\n$_website',
        whatsapp: true,
      );
    } catch (error) {
      if (context.mounted) notice(context, friendlyError(error));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      titleSpacing: 16,
      title: Text(
        context.tr('Refer & Earn'),
        style: const TextStyle(fontSize: 20),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(25),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(colors: [blue, Color(0xff053d83)]),
            boxShadow: const [
              BoxShadow(
                color: Color(0x440752ad),
                offset: Offset(0, 4),
                blurRadius: 12,
              ),
            ],
          ),
          child: Column(
            children: [
              const Icon(Icons.card_giftcard, color: Colors.white, size: 52),
              const SizedBox(height: 11),
              title(
                context.tr('Invite Friends & Earn'),
                color: Colors.white,
                size: 22,
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('Get 30 days free for each friend who subscribes'),
                style: const TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: BookButton(
                  'Share via WhatsApp',
                  () => invite(context),
                  leading: Image.asset(
                    'assets/ic_whatsapp.png',
                    width: 19,
                    height: 19,
                  ),
                  color: const Color(0xff25d366),
                  height: 52,
                  radius: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          decoration: panel(radius: 14),
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: green.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const SizedBox(
                  width: 56,
                  height: 56,
                  child: Icon(Icons.emoji_events, color: green, size: 23),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Total Earned'),
                      style: const TextStyle(color: muted, fontSize: 14),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(
                            text: '0',
                            style: TextStyle(
                              color: green,
                              fontSize: 26,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(
                            text: " ${context.tr('days')}",
                            style: const TextStyle(
                              color: Colors.black38,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          decoration: panel(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(context.tr('How It Works'), size: 16),
              const SizedBox(height: 12),
              for (final (index, (heading, details)) in _steps.indexed)
                _ReferralStep(
                  heading: heading,
                  details: details,
                  last: index == _steps.length - 1,
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          decoration: panel(),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: title(context.tr('Your Referrals'), size: 16),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: pale,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      '0',
                      style: TextStyle(
                        color: blue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 44),
              const Icon(
                Icons.people_outline,
                size: 45,
                color: Color(0xffdedede),
              ),
              const SizedBox(height: 12),
              Text(
                context.tr('No referrals yet'),
                style: const TextStyle(color: muted, fontSize: 14),
              ),
              const SizedBox(height: 3),
              Text(
                context.tr('Share your link to start earning rewards!'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black38, fontSize: 12),
              ),
              const SizedBox(height: 18),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ReferralStep extends StatelessWidget {
  const _ReferralStep({
    required this.heading,
    required this.details,
    required this.last,
  });

  final String heading, details;
  final bool last;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (!last)
        const Positioned(
          left: 13,
          top: 28,
          bottom: 0,
          child: VerticalDivider(width: 1, color: Color(0xffa5d6a7)),
        ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: last
                ? const Center(
                    child: Text('🎁', style: TextStyle(fontSize: 20)),
                  )
                : const Icon(Icons.check_circle, color: green, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(heading),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(details),
                    style: const TextStyle(color: Colors.black38, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

class HelpPage extends StatefulWidget {
  const HelpPage({super.key});

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  String draft = '';
  List<String> photos = [];
  bool picking = false;

  Future<void> pickPhotos() async {
    setState(() => picking = true);
    try {
      final chosen = await NativeActions.supportPhotos();
      if (mounted && chosen.isNotEmpty) setState(() => photos = chosen);
    } catch (error) {
      if (mounted) notice(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> send() async {
    try {
      await NativeActions.support(draft.trim(), photos);
    } catch (error) {
      if (mounted) notice(context, friendlyError(error));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff3f6fa),
    appBar: AppBar(
      titleSpacing: 16,
      title: Text(
        context.tr('Help chat'),
        style: const TextStyle(fontSize: 20),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.support_agent,
                      size: 57,
                      color: Color(0xff4a7ec4),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      context.tr(
                        'Write to us about anything: marking attendance, salary, reports, backup or your plan. We usually reply within minutes.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: muted, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (photos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  for (var index = 0; index < photos.length; index++)
                    InputChip(
                      label: Text('${context.tr('Photo')} ${index + 1}'),
                      onDeleted: () => setState(() => photos.removeAt(index)),
                    ),
                ],
              ),
            ),
          ColoredBox(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: context.tr('Add photos'),
                    onPressed: picking ? null : pickPhotos,
                    icon: const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: blue,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      onChanged: (text) => setState(() => draft = text),
                      decoration: InputDecoration(
                        hintText: context.tr('Write a message'),
                        counterText: '',
                        fillColor: const Color(0xffeef0f2),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: context.tr('Send'),
                    onPressed: draft.trim().isEmpty && photos.isEmpty
                        ? null
                        : send,
                    icon: const Icon(Icons.send_rounded),
                    style: IconButton.styleFrom(foregroundColor: blue),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class BackupPage extends StatefulWidget {
  const BackupPage({super.key, required this.store});
  final BookStore store;
  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  static const _networks = [
    'Off',
    'WiFi Only',
    'Mobile Data Only',
    'WiFi + Mobile Data',
  ];
  bool busy = false;
  BookStore get store => widget.store;

  Future<void> _network() async {
    final current = store.preference('backup_network', _networks.last);
    final next = await sheet<String>(
      context,
      Column(
        children: [
          title(context.tr('Network'), color: ink),
          const SizedBox(height: 12),
          RadioGroup<String>(
            groupValue: current,
            onChanged: (value) => Navigator.pop(context, value),
            child: Column(
              children: [
                for (final network in _networks)
                  RadioListTile<String>(
                    value: network,
                    title: Text(context.tr(network)),
                  ),
              ],
            ),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 11, 16, 10),
    );
    if (next != null) await store.setPreference('backup_network', next);
  }

  String _lastBackup(BuildContext context, Object? stamp) {
    if (stamp == null) return 'No backup yet';
    final time = DateTime.parse(stringValue(stamp)).toLocal();
    final elapsed = DateTime.now().difference(time);
    if (elapsed.inMinutes == 0) {
      return '${context.tr('Last backup')}: ${context.tr('Just now')}';
    }
    if (elapsed.inMinutes < 60) {
      return '${context.tr('Last backup')}: ${elapsed.inMinutes} ${context.tr('minutes ago')}';
    }
    return '${context.tr('Last backup')}: ${context.formatDate(time)}';
  }

  Future<String?> password(bool exporting) {
    final form = GlobalKey<FormState>();
    String pass = '';
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(exporting ? 'Protect backup' : 'Open backup')),
        content: Form(
          key: form,
          child: Input(
            'Backup password',
            secure: true,
            change: (value) => pass = value,
            validate: (value) => value!.length >= 8
                ? null
                : context.tr('Enter at least 8 characters'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Cancel')),
          ),
          TextButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, pass);
            },
            child: Text(context.tr(exporting ? 'Continue' : 'Open')),
          ),
        ],
      ),
    );
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) notice(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export() => run(() async {
    final key = await password(true);
    if (key == null) return;
    final content = await store.makeBackup();
    final saved = await NativeActions.exportBackup(content, key);
    if (mounted) notice(context, saved ? 'Backup saved' : 'Local backup saved');
  });
  Future<void> restoreFile() => run(() async {
    final key = await password(false);
    if (key == null) return;
    final content = await NativeActions.importBackup(key);
    if (content == null || !mounted) return;
    if (!await confirm(
      context,
      'Restore Backup',
      'Replace the local data with this backup?',
      action: 'Restore',
    )) {
      return;
    }
    await store.restoreBackup(content);
    if (mounted) notice(context, 'Backup restored');
  });
  Future<void> snapshotAction(String action, int id) => run(() async {
    if (!await confirm(
      context,
      action == 'restore' ? 'Restore Backup' : 'Delete Backup',
      action == 'restore'
          ? 'Replace the local data with this backup?'
          : 'Are you sure you want to delete this backup?',
      action: action == 'restore' ? 'Restore' : 'Delete',
    )) {
      return;
    }
    if (action == 'restore') {
      await store.restoreSnapshot(id);
    } else {
      await store.deleteSnapshot(id);
    }
    if (mounted) {
      notice(
        context,
        action == 'restore' ? 'Backup restored' : 'Backup deleted',
      );
    }
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        context.tr('Backup & Sync'),
        style: const TextStyle(fontSize: 14),
      ),
    ),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final auto = store.preference('auto_backup', 'false') == 'true';
        final latest = store.snapshots.firstOrNull;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            title(context.tr('Backup Actions'), size: 16),
            const SizedBox(height: 10),
            SettingCard(
              'Backup Now',
              _lastBackup(context, latest?['stamp']),
              Icons.cloud_upload,
              busy ? null : export,
              accent: lightBlue,
            ),
            SettingCard(
              'Restore Backup',
              'Open a saved backup file',
              Icons.cloud_download,
              busy ? null : restoreFile,
              accent: green,
            ),
            const SizedBox(height: 19),
            title(context.tr('Auto Backup'), size: 16),
            const SizedBox(height: 10),
            Container(
              decoration: panel(radius: 14),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SettingCard(
                    'Auto Backup',
                    'Data is backed up automatically after changes',
                    Icons.schedule,
                    null,
                    accent: purple,
                    embedded: true,
                    trailing: Switch(
                      value: auto,
                      onChanged: busy
                          ? null
                          : (value) =>
                                store.setPreference('auto_backup', '$value'),
                    ),
                  ),
                  const Divider(height: 1),
                  SettingCard(
                    'Network',
                    store.preference('backup_network', _networks.last),
                    Icons.public,
                    busy ? null : _network,
                    accent: orange,
                    embedded: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 19),
            title(context.tr('Backup History'), size: 16),
            const SizedBox(height: 10),
            for (final row in store.snapshots)
              SettingCard(
                DateUtils.isSameDay(
                      DateTime.parse(stringValue(row['stamp'])).toLocal(),
                      DateTime.now(),
                    )
                    ? 'Today'
                    : context.formatDate(
                        DateTime.parse(stringValue(row['stamp'])),
                      ),
                '${row['workers']} ${context.tr('Staff')}, ${row['records']} ${context.tr('records')}',
                Icons.inventory_2,
                null,
                accent: const Color(0xff008b7e),
                trailing: PopupMenuButton<String>(
                  enabled: !busy,
                  onSelected: (action) =>
                      snapshotAction(action, intValue(row['id'])),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'restore',
                      child: Text(context.tr('Restore')),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(context.tr('Delete')),
                    ),
                  ],
                ),
              ),
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 15),
            Container(
              decoration: panel(color: const Color(0xffe3f0fc), radius: 12),
              padding: const EdgeInsets.all(15),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, color: blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.tr(
                        'Exported backup files are encrypted and require your backup password.',
                      ),
                      style: const TextStyle(color: blue, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
