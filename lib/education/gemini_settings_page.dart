import 'package:flutter/material.dart';

import 'ai_credential_store.dart';
import 'gemini_api_client.dart';

class GeminiSettingsPage extends StatefulWidget {
  const GeminiSettingsPage({super.key, this.credentialStore, this.apiClient});

  final AiCredentialStore? credentialStore;
  final GeminiApiClient? apiClient;

  @override
  State<GeminiSettingsPage> createState() => _GeminiSettingsPageState();
}

class _GeminiSettingsPageState extends State<GeminiSettingsPage> {
  final _keyController = TextEditingController();
  late final AiCredentialStore _store;
  late final GeminiApiClient _api;
  late final bool _ownsApi;

  bool _loading = true;
  bool _saving = false;
  bool _hasCredential = false;
  bool _showKey = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _store = widget.credentialStore ?? AiCredentialStore();
    _ownsApi = widget.apiClient == null;
    _api = widget.apiClient ?? GeminiApiClient();
    _load();
  }

  Future<void> _load() async {
    try {
      final exists = await _store.hasCredential;
      if (exists) {
        // Verify the Keystore entry can still decrypt; never retain or render
        // the returned plaintext beyond this local check.
        await _store.read();
      }
      if (!mounted) return;
      setState(() {
        _hasCredential = exists;
        _loading = false;
      });
    } on AiCredentialUnavailableException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hasCredential = true;
        _message =
            'کلید قبلی با کلید امن این دستگاه قابل رمزگشایی نیست؛ کلید تازه را وارد کن. اطلاعات تحصیلی حفظ می‌شوند.';
        _messageIsError = true;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message =
            'وضعیت کلید امن قابل خواندن نیست. داده‌های تحصیلی دست‌نخورده باقی می‌مانند.';
        _messageIsError = true;
      });
    }
  }

  Future<void> _verifyAndSave() async {
    if (_saving || !mounted) return;
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() {
        _message = 'کلید شخصی Gemini را وارد کن.';
        _messageIsError = true;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _message = 'در حال بررسی اتصال امن به Gemini…';
      _messageIsError = false;
    });

    try {
      await _api.validateCredential(key);
      await _store.save(key);
      if (!mounted) return;
      _keyController.clear();
      setState(() {
        _saving = false;
        _hasCredential = true;
        _message =
            'کلید تأیید و به‌صورت رمزنگاری‌شده روی همین دستگاه ذخیره شد.';
        _messageIsError = false;
      });
    } on GeminiCredentialException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message = error.message;
        _messageIsError = true;
      });
    } on AiCredentialUnavailableException {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message =
            'ذخیره‌سازی امن این دستگاه در دسترس نیست؛ کلید قبلی تغییر نکرد.';
        _messageIsError = true;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message = 'ذخیره کلید انجام نشد. کلید قبلی و اطلاعات تحصیلی حفظ شدند.';
        _messageIsError = true;
      });
    }
  }

  Future<void> _deleteCredential() async {
    if (_saving || !_hasCredential) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف کلید Gemini؟'),
        content: const Text(
          'فقط کلید AI از این دستگاه حذف می‌شود. پروفایل، برنامه مطالعه و تاریخچه تحصیلی پاک نمی‌شوند.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف کلید'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await _store.delete();
      if (!mounted) return;
      setState(() {
        _saving = false;
        _hasCredential = false;
        _message = 'کلید AI از این دستگاه حذف شد.';
        _messageIsError = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _message = 'حذف کلید انجام نشد. دوباره تلاش کن.';
        _messageIsError = true;
      });
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    if (_ownsApi) _api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('اتصال هوش مصنوعی Gemini')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Icon(Icons.shield_outlined, size: 44),
                const SizedBox(height: 12),
                Text(
                  'کلید شخصی خودت را استفاده کن',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'سیمرغ کلید مشترکی داخل APK ندارد. کلید در همین دستگاه رمزنگاری می‌شود و برای آزمون اتصال، فقط از طریق HTTPS به Google ارسال می‌شود.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : Row(
                            children: [
                              Icon(
                                _hasCredential
                                    ? Icons.verified_user_outlined
                                    : Icons.key_off_outlined,
                                color: _hasCredential
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _hasCredential
                                      ? 'یک کلید رمزنگاری‌شده روی این دستگاه ذخیره است.'
                                      : 'هنوز کلیدی برای Gemini ثبت نشده است.',
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _keyController,
                  enabled: !_saving,
                  obscureText: !_showKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.visiblePassword,
                  decoration: InputDecoration(
                    labelText: _hasCredential
                        ? 'کلید جدید برای جایگزینی'
                        : 'کلید API از Google AI Studio',
                    helperText:
                        'کلید ذخیره‌شده هرگز دوباره نمایش داده نمی‌شود.',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _showKey ? 'پنهان‌کردن کلید' : 'نمایش موقت کلید',
                      onPressed: _saving
                          ? null
                          : () => setState(() => _showKey = !_showKey),
                      icon: Icon(
                        _showKey ? Icons.visibility_off : Icons.visibility,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saving ? null : _verifyAndSave,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.verified_outlined),
                  label: Text(
                    _hasCredential
                        ? 'بررسی و جایگزینی کلید'
                        : 'بررسی و ذخیره کلید',
                  ),
                ),
                if (_hasCredential) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _deleteCredential,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('حذف کلید از این دستگاه'),
                  ),
                ],
                if (_message != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _message!,
                    style: TextStyle(
                      color: _messageIsError ? colors.error : colors.primary,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const Divider(),
                const Text(
                  'نکات مهم امنیت و هزینه',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  '• با استفاده از مشاور، پرسش و بخش مرتبط از گفت‌وگوی اخیر به Google Gemini ارسال می‌شود؛ زمینه تحصیلی فقط با رضایت جداگانه فرستاده می‌شود.\n'
                  '• کلید را فقط از Google AI Studio بساز و در اختیار دیگران قرار نده.\n'
                  '• در Google Cloud، محدودیت API را روی Gemini API بگذار و سهمیه مصرف و هشدار هزینه تنظیم کن.\n'
                  '• کلید هنگام درخواست در حافظه برنامه استفاده می‌شود؛ ابزارهای پیشرفته روی دستگاه روت‌شده ممکن است آن را مشاهده کنند.\n'
                  '• سهمیه رایگان، محدودیت مدل و هزینه‌ها به حساب و شرایط Google بستگی دارد و تضمین نمی‌شود.\n'
                  '• این برنامه برای ارسال درخواست آموزشی به اینترنت نیاز دارد.\n'
                  '• اگر کلید نسخه قدیمی برنامه را استفاده کرده‌ای، آن را در پنل Google لغو و کلید تازه بساز.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
