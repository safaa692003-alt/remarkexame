import 'package:flutter/material.dart';
import '../services/license_service.dart';
import '../services/locale_service.dart';
import '../widgets/language_switcher_button.dart';
import '../widgets/pricing_plans_widget.dart';

class SubscriptionScreen extends StatefulWidget {
  final UserLicenseInfo license;
  final ValueChanged<UserLicenseInfo> onLicenseUpdated;
  final VoidCallback onSignedOut;
  final bool canDismiss;
  final bool isBatchUpgradePrompt;

  const SubscriptionScreen({
    super.key,
    required this.license,
    required this.onLicenseUpdated,
    required this.onSignedOut,
    this.canDismiss = false,
    this.isBatchUpgradePrompt = false,
  });

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final _codeCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _success;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _redeemCode() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _success = null;
    });

    try {
      final updated = await LicenseService.instance.redeemLicenseKey(code);
      if (!mounted) return;
      setState(
        () => _success = tr(
          'تم تفعيل الاشتراك بنجاح!',
          'Subscription activated successfully!',
        ),
      );
      widget.onLicenseUpdated(updated);
      if (widget.canDismiss && mounted) {
        Navigator.pop(context, updated);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshStatus() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await LicenseService.instance.fetchCurrentLicense();
      if (!mounted) return;
      widget.onLicenseUpdated(updated);
      if (updated.hasAccess && widget.canDismiss && mounted) {
        Navigator.pop(context, updated);
      } else if (!updated.hasAccess) {
        setState(
          () => _error = tr(
            'الاشتراك غير مفعّل بعد على هذا الحساب.',
            'Subscription is not active on this account yet.',
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = tr(
          'تعذر التحقق من الخادم: $e',
          'Could not verify with server: $e',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await LicenseService.instance.signOut();
    if (!mounted) return;
    widget.onSignedOut();
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final isSuspended = widget.license.state == LicenseState.suspended;
    final isExpired = widget.license.state == LicenseState.expired;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.canDismiss,
        title: Text(tr('تفعيل الاشتراك', 'Activate Subscription')),
        actions: const [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Center(child: LanguageSwitcherButton()),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                    Icon(
                      isSuspended
                          ? Icons.block_rounded
                          : isExpired
                              ? Icons.timer_off_outlined
                              : widget.isBatchUpgradePrompt
                                  ? Icons.workspace_premium_rounded
                                  : Icons.verified_user_outlined,
                      size: 56,
                      color: isSuspended || isExpired
                          ? Colors.red.shade600
                          : widget.isBatchUpgradePrompt
                              ? const Color(0xFFD97706)
                              : Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isSuspended
                          ? tr('تم إيقاف هذا الحساب مؤقتاً', 'Account Temporarily Suspended')
                          : isExpired
                              ? tr('انتهت الفترة التجريبية (7 أيام)', '7-Day Free Trial Expired')
                              : widget.isBatchUpgradePrompt
                                  ? tr(
                                      'التصحيح المتعدد ميزة للنسخة المدفوعة',
                                      'Batch Grading Requires Upgrade',
                                    )
                                  : tr('تفعيل الاشتراك الكامل', 'Activate Full License'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isSuspended
                          ? tr(
                              'يرجى التواصل مع إدارة البرنامج لمراجعة حالة حسابك.',
                              'Please contact support to review your account status.',
                            )
                          : widget.isBatchUpgradePrompt
                              ? tr(
                                  'في الفترة التجريبية (7 أيام) يمكنك تصحيح كل ورقة على حدة. لتصحيح مجموعة أوراق أو ملف PDF متعدد الصفحات دفعة واحدة، يرجى ترقية حسابك بإدخال كود التفعيل أو التواصل معنا للشراء.',
                                  'During the 7-day free trial, you can grade one sheet at a time. To grade multiple images or multi-page PDFs in one batch, upgrade your account with a license key or contact us to purchase.',
                                )
                              : tr(
                                  'للاستمرار في استخدام مصحح الاختبارات، أدخل كود التفعيل الذي حصلت عليه بعد الشراء، أو تواصل معنا لتفعيل حسابك مباشرة.',
                                  'To continue using Smart Exam Grader, enter your license key or contact us to activate your account.',
                                ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.account_circle_outlined, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.license.email,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Colors.red.shade800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                    if (_success != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _success!,
                          style: TextStyle(
                            color: Colors.green.shade800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                    if (!isSuspended) ...[
                      const SizedBox(height: 18),
                      TextField(
                        controller: _codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          labelText: tr('كود التفعيل (License Key)', 'License Key'),
                          hintText: 'EXM-XXXX-XXXX-XXXX',
                          prefixIcon: const Icon(Icons.vpn_key_outlined),
                        ),
                        onSubmitted: (_) => _redeemCode(),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _redeemCode,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(tr('تفعيل الكود الآن', 'Activate Key Now')),
                      ),
                    ],
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _refreshStatus,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(
                        tr(
                          'تحديث حالة الصلاحية من الخادم',
                          'Refresh License Status',
                        ),
                      ),
                    ),
                        if (!widget.canDismiss) ...[
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _busy ? null : _signOut,
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: Text(tr('تسجيل الخروج', 'Sign Out')),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                ),
                const SizedBox(height: 32),
                const PricingPlansWidget(showFreeTrialPlan: false),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
