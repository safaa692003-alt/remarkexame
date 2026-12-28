import 'package:flutter/material.dart';
import '../services/export_platform.dart';
import '../services/locale_service.dart';
import 'language_switcher_button.dart';

class PricingPlansWidget extends StatelessWidget {
  final VoidCallback? onSelectFreeTrial;
  final bool showFreeTrialPlan;

  const PricingPlansWidget({
    super.key,
    this.onSelectFreeTrial,
    this.showFreeTrialPlan = true,
  });

  static const String _whatsAppDigits = '9647711059175';

  void _orderViaWhatsApp(BuildContext context, String planName, String price) {
    final msg = tr(
      'مرحباً فريق N.Z.remark، أرغب بالاشتراك في ($planName - $price).',
      'Hello N.Z.remark team, I would like to subscribe to ($planName - $price).',
    );
    final url =
        'https://wa.me/$_whatsAppDigits?text=${Uri.encodeComponent(msg)}';
    openExternalUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);

    final plans = <_PlanSpec>[
      if (showFreeTrialPlan)
        _PlanSpec(
          name: tr('التجربة المجانية', 'Free Trial'),
          badge: tr('للتجربة', 'Starter'),
          price: '\$0',
          period: tr('لمدة 7 أيام', 'For 7 Days'),
          secondaryPrice: tr('بدون بطاقة بنكية', 'No credit card required'),
          accentColor: const Color(0xFF475569),
          icon: Icons.rocket_launch_outlined,
          features: [
            tr('إنشاء الاختبارات ومفتاح الإجابة', 'Create exams & answer keys'),
            tr('طباعة أوراق التظليل بمقاس A4', 'Print standard A4 OMR sheets'),
            tr('تصحيح ورقة واحدة في كل مرة', 'Grade one sheet at a time'),
            tr('تصدير النتائج إلى Excel', 'Export results to Excel (.xlsx)'),
          ],
          ctaLabel: tr('ابدأ التجربة المجانية', 'Start Free Trial'),
          isFree: true,
        ),
      _PlanSpec(
        name: tr('باقة المعلم / الأستاذ', 'Teacher Plan'),
        badge: tr('للأفراد', 'Individual'),
        price: '\$5',
        period: tr('شهرياً', '/ month'),
        secondaryPrice: tr('أو \$19 سنوياً (توفير 68%)', 'or \$19 / year (Save 68%)'),
        accentColor: const Color(0xFF0284C7),
        icon: Icons.person_outline_rounded,
        features: [
          tr('تصحيح متعدد غير محدود (صور + PDF)', 'Unlimited batch grading (Images & PDF)'),
          tr('تحليل دقيق لنسبة النجاح لكل سؤال', 'Per-question accuracy analytics'),
          tr('تصدير Excel وإرسال النتائج بالبريد', 'Excel export & email student results'),
          tr('دعم فني مباشر عبر واتساب', 'Direct WhatsApp support'),
        ],
        ctaLabel: tr('اطلب باقة المعلم', 'Order Teacher Plan'),
      ),
      _PlanSpec(
        name: tr('باقة المدرسة / المعهد', 'School & Institute'),
        badge: tr('الأكثر مبيعاً', 'Most Popular'),
        price: '\$79',
        period: tr('سنوياً', '/ year'),
        secondaryPrice: tr('تصحيح جماعي غير محدود طوال العام', 'Unlimited batch grading all year'),
        accentColor: const Color(0xFF1D4ED8),
        icon: Icons.school_outlined,
        highlighted: true,
        features: [
          tr('جميع مزايا باقة المعلم غير المحدودة', 'All unlimited Teacher features'),
          tr('دعم الماسح الضوئي السريع (ADF)', 'High-speed ADF scanner batch support'),
          tr('مراقبة مجلد السكانر للتصحيح التلقائي', 'Auto-grading scanner watch folder'),
          tr('أولوية الدعم الفني وتدريب سريع', 'Priority support & quick onboarding'),
        ],
        ctaLabel: tr('اطلب باقة المدرسة الآن', 'Order School Plan'),
      ),
      _PlanSpec(
        name: tr('الترخيص الدائم (المؤسسات)', 'Lifetime Institution'),
        badge: tr('مدى الحياة', 'Lifetime'),
        price: '\$249',
        period: tr('دفعة واحدة', 'One-time'),
        secondaryPrice: tr('بدون أي رسوم سنوية متكررة', 'Zero recurring annual fees'),
        accentColor: const Color(0xFF7C3AED),
        icon: Icons.workspace_premium_rounded,
        features: [
          tr('ترخيص دائم مدى الحياة بدون تجديد', 'Permanent lifetime license'),
          tr('جميع الميزات والتحديثات المستقبلية', 'All features & future updates'),
          tr('مثالي للجامعات واللجان الامتحانية', 'Ideal for universities & exam boards'),
          tr('دعم فني مباشر ومخصص للمؤسسة', 'Dedicated direct technical support'),
        ],
        ctaLabel: tr('اطلب الترخيص الدائم', 'Order Lifetime License'),
      ),
    ];

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.sell_outlined,
                size: 16,
                color: Color(0xFF1D4ED8),
              ),
              const SizedBox(width: 6),
              Text(
                tr('خطط مرنة تناسب الأفراد والمؤسسات', 'Flexible Plans for Teachers & Institutions'),
                style: const TextStyle(
                  color: Color(0xFF1D4ED8),
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          tr('الباقات والأسعار', 'Pricing & Plans'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          tr(
            'ابدأ مجاناً لمدة 7 أيام، ثم اختر الباقة المناسبة لك لتفعيل التصحيح المتعدد غير المحدود',
            'Start free for 7 days, then choose the plan that fits your needs for unlimited batch grading',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
        ),
        const SizedBox(height: 26),
        LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth;
            final cols = maxW >= 1020
                ? plans.length.clamp(1, 4)
                : maxW >= 620
                    ? 2
                    : 1;
            const gap = 16.0;
            final cardW = (maxW - gap * (cols - 1)) / cols;

            return Wrap(
              spacing: gap,
              runSpacing: gap,
              alignment: WrapAlignment.center,
              children: [
                for (final plan in plans)
                  SizedBox(
                    width: cardW,
                    child: _PricingCard(
                      plan: plan,
                      onPressed: () {
                        if (plan.isFree) {
                          onSelectFreeTrial?.call();
                        } else {
                          _orderViaWhatsApp(
                            context,
                            plan.name,
                            '${plan.price} ${plan.period}',
                          );
                        }
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Full dedicated Pricing & Plans page with top language switcher.
class PricingPlansScreen extends StatelessWidget {
  final VoidCallback? onSelectFreeTrial;
  final bool showFreeTrialPlan;

  const PricingPlansScreen({
    super.key,
    this.onSelectFreeTrial,
    this.showFreeTrialPlan = true,
  });

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(
          tr('الباقات والأسعار', 'Pricing & Plans'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Center(child: LanguageSwitcherButton()),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
            child: PricingPlansWidget(
              showFreeTrialPlan: showFreeTrialPlan,
              onSelectFreeTrial: () {
                Navigator.pop(context);
                onSelectFreeTrial?.call();
              },
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showPricingPlansSheet(
  BuildContext context, {
  VoidCallback? onSelectFreeTrial,
  bool showFreeTrialPlan = false,
}) async {
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => PricingPlansScreen(
        showFreeTrialPlan: showFreeTrialPlan,
        onSelectFreeTrial: onSelectFreeTrial,
      ),
    ),
  );
}

class _PlanSpec {
  final String name;
  final String badge;
  final String price;
  final String period;
  final String secondaryPrice;
  final Color accentColor;
  final IconData icon;
  final List<String> features;
  final String ctaLabel;
  final bool highlighted;
  final bool isFree;

  const _PlanSpec({
    required this.name,
    required this.badge,
    required this.price,
    required this.period,
    required this.secondaryPrice,
    required this.accentColor,
    required this.icon,
    required this.features,
    required this.ctaLabel,
    this.highlighted = false,
    this.isFree = false,
  });
}

class _PricingCard extends StatelessWidget {
  final _PlanSpec plan;
  final VoidCallback onPressed;

  const _PricingCard({
    required this.plan,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: plan.highlighted
              ? plan.accentColor
              : const Color(0xFFE2E8F0),
          width: plan.highlighted ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: (plan.highlighted ? plan.accentColor : Colors.black)
                .withValues(alpha: plan.highlighted ? 0.14 : 0.04),
            blurRadius: plan.highlighted ? 24 : 12,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: plan.accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(plan.icon, color: plan.accentColor, size: 22),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: plan.highlighted
                      ? plan.accentColor
                      : plan.accentColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  plan.badge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: plan.highlighted ? Colors.white : plan.accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            plan.name,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                plan.price,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: plan.accentColor,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                plan.period,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            plan.secondaryPrice,
            style: TextStyle(
              fontSize: 12,
              color: plan.highlighted
                  ? const Color(0xFF1E40AF)
                  : Colors.grey.shade600,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Divider(height: 24),
          for (final f in plan.features)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 17,
                    color: plan.accentColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      f,
                      style: const TextStyle(
                        fontSize: 12.8,
                        color: Color(0xFF334155),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          if (plan.highlighted)
            FilledButton.icon(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: plan.accentColor,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.chat_rounded, size: 17),
              label: Text(
                plan.ctaLabel,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: plan.accentColor,
                side: BorderSide(color: plan.accentColor.withValues(alpha: 0.6)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(
                plan.isFree ? Icons.arrow_forward_rounded : Icons.chat_outlined,
                size: 17,
              ),
              label: Text(
                plan.ctaLabel,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }
}
