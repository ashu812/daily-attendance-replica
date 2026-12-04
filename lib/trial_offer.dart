import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'trial_demo.dart';
import 'ui.dart';

class TrialOfferPage extends StatefulWidget {
  const TrialOfferPage({super.key});

  static Future<bool?> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<bool>(
      builder: (_) => const TrialOfferPage(),
      fullscreenDialog: true,
    ),
  );

  @override
  State<TrialOfferPage> createState() => _TrialOfferPageState();
}

enum _PaymentOption {
  paytm('Paytm', 'ic_paytm.png'),
  phonePe('PhonePe', 'ic_phonepe.png'),
  googlePay('Google Pay', 'ic_google_pay.png'),
  amazonPay('Amazon Pay', 'ic_amazon_pay.png'),
  qrCode('QR Code');

  const _PaymentOption(this.label, [this.asset]);

  final String label;
  final String? asset;

  Widget icon(double size) => asset == null
      ? Icon(Icons.qr_code_2, color: blue, size: size)
      : Image.asset('assets/trial/$asset', width: size, height: size);
}

class _TrialOfferPageState extends State<TrialOfferPage> {
  static const _dark = Color(0xff212121);
  static const _light = Color(0xff9e9e9e);
  static const _benefits = [
    (Icons.event_available, 'Quick Attendance', 'Quick\nAttendance'),
    (Icons.account_balance_wallet, 'Daily Cashbook', 'Daily\nCashbook'),
    (Icons.people_outline, 'Staff Records', 'Staff\nRecords'),
    (Icons.edit_note, 'Easy Edits Anytime', 'Easy Edits\nAnytime'),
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

  _PaymentOption _payment = _PaymentOption.paytm;

  String _offerText(String template) => context
      .tr(template)
      .replaceAll('{days}', '1')
      .replaceAll('{amount}', '199')
      .replaceAll('{period}', context.tr('per month'));

  Future<void> _choosePayment() async {
    final choice = await sheet<_PaymentOption>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title(context.tr('Select UPI App'), color: _dark),
          const SizedBox(height: 8),
          for (final option in _PaymentOption.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: option.icon(30),
              title: Text(context.tr(option.label)),
              subtitle: option == _PaymentOption.qrCode
                  ? Text(context.tr('Scan with any UPI app on another phone'))
                  : null,
              trailing: Icon(
                option == _payment
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: option == _payment ? blue : muted,
              ),
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    );
    if (mounted && choice != null) setState(() => _payment = choice);
  }

  void _showFaq() => sheet<void>(
    context,
    Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(context.tr('Frequently Asked Questions'), color: _dark),
        const SizedBox(height: 8),
        for (final (index, (question, answer)) in _questions.indexed)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 12),
            expandedAlignment: Alignment.centerLeft,
            leading: Text(
              'Q${index + 1}.',
              style: const TextStyle(
                color: _light,
                fontWeight: FontWeight.w600,
              ),
            ),
            title: Text(context.tr(question)),
            children: [Text(context.tr(answer))],
          ),
      ],
    ),
  );

  Widget _feature(IconData icon, String label, String englishLines) {
    final text = context.tr(label);
    return Flexible(
      child: Column(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xfff4f6f9),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xffb0c7e4)),
              boxShadow: const [
                BoxShadow(color: Color(0x0d000000), blurRadius: 7),
              ],
            ),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, size: 20, color: blue),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            text == label ? englishLines : text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 11, height: 1.43),
          ),
        ],
      ),
    );
  }

  Widget _offer() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 68, 16, 16),
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.circle, size: 6, color: blue),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                context.tr('YOUR POCKET STAFF REGISTER'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: _dark,
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                  letterSpacing: 1.15,
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Icon(Icons.circle, size: 6, color: blue),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            Text(
              context.tr('Start your FREE trial for'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                color: _dark,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
            const Text(
              '₹199',
              style: TextStyle(
                fontSize: 22,
                height: 1.2,
                color: _light,
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.lineThrough,
                decorationColor: _light,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          '₹2',
          style: TextStyle(
            color: blue,
            fontSize: 48,
            height: 1.25,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.tr('Refunded instantly'),
          style: const TextStyle(
            color: muted,
            fontSize: 11,
            height: 1.45,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          _offerText('{days}-day free trial, then ₹{amount} {period}'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: _light, fontSize: 11, height: 1.4),
        ),
        const SizedBox(height: 5),
        FractionallySizedBox(
          widthFactor: .86,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: const AspectRatio(aspectRatio: 16 / 9, child: TrialDemo()),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          context.tr('MADE FOR ATTENDANCE & CASH MANAGEMENT'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: blue,
            fontSize: 10,
            height: 1.4,
            fontWeight: FontWeight.w500,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 32),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final (icon, label, englishLines) in _benefits)
                _feature(icon, label, englishLines),
            ],
          ),
        ),
        const SizedBox(height: 11),
        TextButton.icon(
          onPressed: _showFaq,
          icon: const Icon(Icons.help_outline, size: 18),
          label: Text(context.tr('Frequently Asked Questions')),
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            textStyle: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _footer() => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0xffeeeeee))),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 13, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _offerText(
              'After the {days}-day free trial, UPI AutoPay charges ₹{amount} {period} until you cancel. Cancel anytime in your UPI app or in Settings.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: _light, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 10),
          Material(
            color: Colors.white,
            child: InkWell(
              onTap: _choosePayment,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('Pay via'),
                        style: const TextStyle(color: _light, fontSize: 14),
                      ),
                    ),
                    _payment.icon(28),
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
                      child: Text(
                        context.tr(_payment.label),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _dark,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, color: muted, size: 24),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [blue, Color(0xff498fd7)]),
              ),
              child: InkWell(
                onTap: () => Navigator.of(context).pop(true),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 58),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Text(
                        _offerText('START {days}-DAY FREE TRIAL'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(child: SingleChildScrollView(child: _offer())),
                _footer(),
              ],
            ),
            Positioned(
              right: 0,
              top: 0,
              child: IconButton(
                tooltip: context.tr('Close'),
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.close, color: muted, size: 24),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
