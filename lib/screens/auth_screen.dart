import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/license_service.dart';
import '../services/locale_service.dart';
import '../widgets/language_switcher_button.dart';

class AuthScreen extends StatefulWidget {
  final ValueChanged<UserLicenseInfo> onAuthenticated;

  const AuthScreen({super.key, required this.onAuthenticated});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _jobTitleCtrl = TextEditingController();
  final _institutionCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  String? _selectedCountry;
  String? _selectedLanguage;

  /// Open registration form by default when entering from
  /// "دخول التطبيق" or "ابدأ الآن (تجربة مجانية 7 أيام)".
  bool _isRegister = true;
  bool _loading = false;
  bool _obscure = true;
  String? _errorText;

  static const List<(String, String)> _countries = [
    ('العراق', 'Iraq'),
    ('المملكة العربية السعودية', 'Saudi Arabia'),
    ('مصر', 'Egypt'),
    ('الإمارات العربية المتحدة', 'United Arab Emirates'),
    ('الأردن', 'Jordan'),
    ('الكويت', 'Kuwait'),
    ('قطر', 'Qatar'),
    ('البحرين', 'Bahrain'),
    ('سلطنة عُمان', 'Oman'),
    ('اليمن', 'Yemen'),
    ('سوريا', 'Syria'),
    ('لبنان', 'Lebanon'),
    ('فلسطين', 'Palestine'),
    ('السودان', 'Sudan'),
    ('ليبيا', 'Libya'),
    ('تونس', 'Tunisia'),
    ('الجزائر', 'Algeria'),
    ('المغرب', 'Morocco'),
    ('موريتانيا', 'Mauritania'),
    ('الصومال', 'Somalia'),
    ('جيبوتي', 'Djibouti'),
    ('جزر القمر', 'Comoros'),
    ('تركيا', 'Turkey'),
    ('دولة أخرى', 'Other Country'),
  ];

  static const List<String> _interfaceLanguages = [
    'العربية',
    'English',
  ];

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _jobTitleCtrl.dispose();
    _institutionCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  String _translateError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return tr(
            'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
            'Invalid email or password.',
          );
        case 'email-already-in-use':
          return tr(
            'هذا البريد الإلكتروني مسجل مسبقاً. اضغط "لديك حساب بالفعل؟ تسجيل الدخول" للدخول مباشرة.',
            'This email is already registered. Tap "Already have an account? Sign In" below.',
          );
        case 'weak-password':
          return tr(
            'كلمة المرور ضعيفة جداً (يجب أن تكون 6 أحرف على الأقل).',
            'Password is too weak (must be at least 6 characters).',
          );
        case 'invalid-email':
          return tr(
            'صيغة البريد الإلكتروني غير صحيحة.',
            'Invalid email address format.',
          );
        case 'network-request-failed':
          return tr(
            'تعذر الاتصال بالإنترنت. يرجى التحقق من الشبكة والمحاولة مجدداً.',
            'Network error. Please check your internet connection and try again.',
          );
        case 'too-many-requests':
          return tr(
            'محاولات كثيرة متكررة. يرجى الانتظار قليلاً ثم المحاولة.',
            'Too many attempts. Please wait a moment and try again.',
          );
        case 'configuration-not-found':
        case 'operation-not-allowed':
          return tr(
            'خدمة التسجيل بالبريد الإلكتروني غير مفعّلة في إعدادات Firebase.',
            'Email/Password authentication is not enabled in Firebase settings.',
          );
      }
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _loading) return;
    setState(() {
      _loading = true;
      _errorText = null;
    });

    try {
      if (_isRegister && _selectedLanguage != null) {
        await LocaleService.instance.setLanguageCode(
          _selectedLanguage == 'English' ? 'en' : 'ar',
        );
      }
      final info = _isRegister
          ? await LicenseService.instance.registerWithEmail(
              firstName: _firstNameCtrl.text,
              lastName: _lastNameCtrl.text,
              email: _emailCtrl.text,
              phone: _phoneCtrl.text,
              jobTitle: _jobTitleCtrl.text,
              institution: _institutionCtrl.text,
              country: _selectedCountry ?? '',
              interfaceLanguage: _selectedLanguage ?? '',
              password: _passwordCtrl.text,
            )
          : await LicenseService.instance.signInWithEmail(
              email: _emailCtrl.text,
              password: _passwordCtrl.text,
            );
      if (!mounted) return;
      widget.onAuthenticated(info);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = _translateError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _fieldDecoration({
    required String hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: Colors.grey.shade500,
        fontSize: 14,
        fontWeight: FontWeight.normal,
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF1D4ED8), width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.red.shade400),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.red.shade600, width: 1.6),
      ),
    );
  }

  Widget _labeledField({
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, left: 2, right: 2),
          child: Text.rich(
            TextSpan(
              text: '$label ',
              style: const TextStyle(
                color: Color(0xFF1D4ED8),
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
              children: const [
                TextSpan(
                  text: '*',
                  style: TextStyle(
                    color: Color(0xFFEA580C),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }

  Widget _responsivePair({
    required bool isWide,
    required Widget first,
    required Widget second,
  }) {
    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 18),
          Expanded(child: second),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        first,
        const SizedBox(height: 16),
        second,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    watchLocale(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 660;
    final isEn = LocaleService.instance.isEnglish;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          _isRegister
              ? tr('تسجيل بيانات الحساب والتجربة المجانية', 'Account Registration & Free Trial')
              : tr('تسجيل الدخول للبرنامج', 'Sign In to Smart Exam Grader'),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Center(child: LanguageSwitcherButton()),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _isRegister ? 820 : 460),
            child: Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 36 : 20,
                  vertical: 28,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_isRegister) ...[
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.asset(
                              'assets/images/app_logo.png',
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Text(
                        _isRegister
                            ? tr(
                                'سجّل بياناتك الآن للحصول على رابط التحميل وابدأ فورًا',
                                'Register Your Details Now & Start Immediately',
                              )
                            : tr(
                                'تسجيل الدخول إلى مصحح الاختبارات الذكي',
                                'Sign In to Smart Exam Grader',
                              ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: isWide ? 22 : 18,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _isRegister
                            ? tr(
                                'املأ البيانات المطلوبة أدناه لتفعيل حسابك وبدء التجربة المجانية لمدة 7 أيام',
                                'Fill in the required fields below to activate your 7-day free trial',
                              )
                            : tr(
                                'أدخل بريدك الإلكتروني وكلمة المرور للوصول إلى حسابك',
                                'Enter your email and password to access your account',
                              ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (_errorText != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Text(
                            _errorText!,
                            style: TextStyle(
                              color: Colors.red.shade800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (_isRegister) ...[
                        _responsivePair(
                          isWide: isWide,
                          first: _labeledField(
                            label: tr('الاسم الأول', 'First Name'),
                            child: TextFormField(
                              controller: _firstNameCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(
                                hint: tr('أدخل اسمك الأول', 'Enter your first name'),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().length < 2)
                                      ? tr(
                                          'يرجى إدخال الاسم الأول',
                                          'Please enter your first name',
                                        )
                                      : null,
                            ),
                          ),
                          second: _labeledField(
                            label: tr('الاسم الأخير', 'Last Name'),
                            child: TextFormField(
                              controller: _lastNameCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(
                                hint: tr('أدخل اسم العائلة', 'Enter your last name'),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().length < 2)
                                      ? tr(
                                          'يرجى إدخال اسم العائلة',
                                          'Please enter your last name',
                                        )
                                      : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _responsivePair(
                          isWide: isWide,
                          first: _labeledField(
                            label: tr('البريد الإلكتروني', 'Email Address'),
                            child: TextFormField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              textDirection: TextDirection.ltr,
                              textAlign: isEn ? TextAlign.left : TextAlign.right,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(
                                hint: 'example@email.com',
                              ),
                              validator: (v) {
                                final clean = (v ?? '').trim();
                                if (clean.isEmpty ||
                                    !clean.contains('@') ||
                                    !clean.contains('.')) {
                                  return tr(
                                    'يرجى إدخال بريد إلكتروني صحيح',
                                    'Please enter a valid email address',
                                  );
                                }
                                return null;
                              },
                            ),
                          ),
                          second: _labeledField(
                            label: tr('رقم الهاتف', 'Phone Number'),
                            child: TextFormField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(
                                hint: tr(
                                  'يفضل إدخال رقم واتساب',
                                  'WhatsApp number preferred',
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().length < 7)
                                      ? tr(
                                          'يرجى إدخال رقم هاتف صحيح',
                                          'Please enter a valid phone number',
                                        )
                                      : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _responsivePair(
                          isWide: isWide,
                          first: _labeledField(
                            label: tr('المسمى الوظيفي', 'Job Title'),
                            child: TextFormField(
                              controller: _jobTitleCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(
                                hint: tr(
                                  'مثال: أستاذ، عميد كلية، مدير مدرسة',
                                  'e.g. Professor, Dean, School Principal',
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().length < 2)
                                      ? tr(
                                          'يرجى إدخال المسمى الوظيفي',
                                          'Please enter your job title',
                                        )
                                      : null,
                            ),
                          ),
                          second: _labeledField(
                            label: tr('اسم المؤسسة التعليمية', 'Educational Institution'),
                            child: TextFormField(
                              controller: _institutionCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: _fieldDecoration(
                                hint: tr(
                                  'مثال: جامعة القاهرة / مدرسة الأمل',
                                  'e.g. Cairo University / Al-Amal School',
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().length < 2)
                                      ? tr(
                                          'يرجى إدخال اسم المؤسسة التعليمية',
                                          'Please enter your institution name',
                                        )
                                      : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _responsivePair(
                          isWide: isWide,
                          first: _labeledField(
                            label: tr('الدولة', 'Country'),
                            child: DropdownButtonFormField<String>(
                              initialValue: _selectedCountry,
                              isExpanded: true,
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Color(0xFF1D4ED8),
                              ),
                              decoration: _fieldDecoration(
                                hint: tr('اختر الدولة', 'Select Country'),
                              ),
                              hint: Text(
                                tr('اختر الدولة', 'Select Country'),
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 14,
                                  fontWeight: FontWeight.normal,
                                ),
                              ),
                              items: _countries
                                  .map(
                                    (c) => DropdownMenuItem(
                                      value: c.$1,
                                      child: Text(isEn ? c.$2 : c.$1),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedCountry = v),
                              validator: (v) => (v == null || v.isEmpty)
                                  ? tr(
                                      'يرجى اختيار الدولة',
                                      'Please select your country',
                                    )
                                  : null,
                            ),
                          ),
                          second: _labeledField(
                            label: tr('واجهة البرنامج', 'App Interface Language'),
                            child: DropdownButtonFormField<String>(
                              initialValue: _selectedLanguage,
                              isExpanded: true,
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Color(0xFF1D4ED8),
                              ),
                              decoration: _fieldDecoration(
                                hint: tr(
                                  'اختر لغة واجهة البرنامج',
                                  'Select interface language',
                                ),
                              ),
                              hint: Text(
                                tr(
                                  'اختر لغة واجهة البرنامج',
                                  'Select interface language',
                                ),
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 14,
                                  fontWeight: FontWeight.normal,
                                ),
                              ),
                              items: _interfaceLanguages
                                  .map(
                                    (l) => DropdownMenuItem(
                                      value: l,
                                      child: Text(l),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                setState(() => _selectedLanguage = v);
                                if (v != null) {
                                  LocaleService.instance.setLanguageCode(
                                    v == 'English' ? 'en' : 'ar',
                                  );
                                }
                              },
                              validator: (v) => (v == null || v.isEmpty)
                                  ? tr(
                                      'يرجى اختيار لغة واجهة البرنامج',
                                      'Please select interface language',
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _labeledField(
                          label: tr('كلمة المرور', 'Password'),
                          child: TextFormField(
                            controller: _passwordCtrl,
                            obscureText: _obscure,
                            decoration: _fieldDecoration(
                              hint: tr(
                                'أدخل كلمة مرور لحسابك (6 أحرف على الأقل)',
                                'Enter a password (at least 6 characters)',
                              ),
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (v) => (v == null || v.length < 6)
                                ? tr(
                                    'كلمة المرور يجب أن تكون 6 أحرف على الأقل',
                                    'Password must be at least 6 characters',
                                  )
                                : null,
                            onFieldSubmitted: (_) => _submit(),
                          ),
                        ),
                      ] else ...[
                        _labeledField(
                          label: tr('البريد الإلكتروني', 'Email Address'),
                          child: TextFormField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            textDirection: TextDirection.ltr,
                            textAlign: isEn ? TextAlign.left : TextAlign.right,
                            textInputAction: TextInputAction.next,
                            decoration: _fieldDecoration(
                              hint: 'example@email.com',
                            ),
                            validator: (v) => (v == null || !v.contains('@'))
                                ? tr(
                                    'يرجى إدخال بريد إلكتروني صحيح',
                                    'Please enter a valid email address',
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _labeledField(
                          label: tr('كلمة المرور', 'Password'),
                          child: TextFormField(
                            controller: _passwordCtrl,
                            obscureText: _obscure,
                            decoration: _fieldDecoration(
                              hint: tr('أدخل كلمة المرور', 'Enter your password'),
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (v) => (v == null || v.length < 6)
                                ? tr(
                                    'كلمة المرور يجب أن تكون 6 أحرف على الأقل',
                                    'Password must be at least 6 characters',
                                  )
                                : null,
                            onFieldSubmitted: (_) => _submit(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _loading ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1D4ED8),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _isRegister
                                    ? tr(
                                        'تسجيل البيانات وبدء التجربة المجانية (7 أيام)',
                                        'Register & Start 7-Day Free Trial',
                                      )
                                    : tr('تسجيل الدخول', 'Sign In'),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () => setState(() {
                                  _isRegister = !_isRegister;
                                  _errorText = null;
                                }),
                        child: Text(
                          _isRegister
                              ? tr(
                                  'لديك حساب بالفعل؟ تسجيل الدخول',
                                  'Already have an account? Sign In',
                                )
                              : tr(
                                  'مستخدم جديد؟ سجّل بياناتك لبدء تجربة مجانية 7 أيام',
                                  'New user? Register for a 7-day free trial',
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
