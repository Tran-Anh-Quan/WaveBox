import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/config/admin_credentials.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/ui_kit.dart';
import '../viewmodel/auth_viewmodel.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _remember = false;

  @override
  void initState() {
    super.initState();
    _loadRemembered();
  }

  /// Đọc email/mật khẩu đã ghi nhớ (nếu có) để điền sẵn.
  Future<void> _loadRemembered() async {
    final p = await SharedPreferences.getInstance();
    if (!(p.getBool('remember_login') ?? false)) return;
    if (!mounted) return;
    setState(() {
      _remember = true;
      _email.text = p.getString('remember_email') ?? '';
      _pass.text = p.getString('remember_password') ?? '';
    });
  }

  /// Lưu hoặc xóa thông tin ghi nhớ theo lựa chọn checkbox.
  Future<void> _saveRemembered() async {
    final p = await SharedPreferences.getInstance();
    if (_remember) {
      await p.setBool('remember_login', true);
      await p.setString('remember_email', _email.text.trim());
      await p.setString('remember_password', _pass.text);
    } else {
      await p.remove('remember_login');
      await p.remove('remember_email');
      await p.remove('remember_password');
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  InputDecoration _glassInput(
    BuildContext context, {
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: dark ? Colors.white.withOpacity(0.45) : Colors.black45,
        fontSize: 14.5,
      ),
      prefixIcon: Icon(
        icon,
        size: 20,
        color: dark ? Colors.white60 : Colors.black54,
      ),
      suffixIcon: suffix,
      filled: true,
      fillColor: dark
          ? Colors.white.withOpacity(0.05)
          : Colors.black.withOpacity(0.03),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: dark
              ? Colors.white.withOpacity(0.14)
              : Colors.black.withOpacity(0.08),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFEC4899), width: 1.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AuthViewModel>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              // ── Nút Back tròn kính mờ góc trên trái ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dark
                            ? Colors.white.withOpacity(0.08)
                            : Colors.black.withOpacity(0.05),
                        border: Border.all(
                          color: dark
                              ? Colors.white.withOpacity(0.18)
                              : Colors.black.withOpacity(0.10),
                        ),
                      ),
                      child: const Icon(Icons.arrow_back_rounded, size: 20),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // ── Logo Wavebox phát sáng ──
                          Center(
                            child: Container(
                              width: 82,
                              height: 82,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(22),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFEC4899)
                                        .withOpacity(0.42),
                                    blurRadius: 28,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(22),
                                child: Image.asset(
                                  'assets/images/wavebox_logo.png',
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            vm.isRegisterMode
                                ? 'Tạo tài khoản'
                                : 'Chào mừng trở lại',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            vm.isRegisterMode
                                ? 'Đăng ký để đồng bộ playlist, yêu thích và lịch sử trên mọi thiết bị'
                                : 'Đăng nhập để mở khóa nội dung online và đồng bộ dữ liệu',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: dark ? Colors.white70 : Colors.black54,
                              fontSize: 13.5,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 24),

                          // ── Form Glassmorphic Card ──
                          Container(
                            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                            decoration: AppTheme.softCard(context, radius: 28),
                            child: Column(
                              children: [
                                if (vm.isRegisterMode) ...[
                                  TextField(
                                    controller: _name,
                                    textInputAction: TextInputAction.next,
                                    decoration: _glassInput(
                                      context,
                                      hint: 'Tên hiển thị',
                                      icon: Icons.person_outline_rounded,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                TextField(
                                  controller: _email,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  decoration: _glassInput(
                                    context,
                                    hint: 'Email',
                                    icon: Icons.mail_outline_rounded,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _pass,
                                  obscureText: _obscure,
                                  textInputAction: TextInputAction.done,
                                  decoration: _glassInput(
                                    context,
                                    hint: 'Mật khẩu',
                                    icon: Icons.lock_outline_rounded,
                                    suffix: IconButton(
                                      icon: Icon(
                                        _obscure
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        size: 20,
                                        color: dark
                                            ? Colors.white60
                                            : Colors.black54,
                                      ),
                                      onPressed: () =>
                                          setState(() => _obscure = !_obscure),
                                    ),
                                  ),
                                ),
                                if (!vm.isRegisterMode) ...[
                                  const SizedBox(height: 6),
                                  CheckboxListTile(
                                    value: _remember,
                                    onChanged: (v) =>
                                        setState(() => _remember = v ?? false),
                                    controlAffinity: ListTileControlAffinity.leading,
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    title: Text(
                                      'Ghi nhớ mật khẩu',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: dark ? Colors.white70 : Colors.black87,
                                      ),
                                    ),
                                  ),
                                ],
                                if (vm.error != null) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.red.withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: Colors.redAccent.withOpacity(0.35),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.error_outline_rounded,
                                            color: Colors.redAccent, size: 18),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            vm.error!,
                                            style: const TextStyle(
                                              color: Colors.redAccent,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 18),

                                // ── Nút Đăng nhập / Đăng ký pill gradient ──
                                SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: vm.loading
                                          ? null
                                          : () async {
                                              final ok = vm.isRegisterMode
                                                  ? await vm.registerEmail(
                                                      _email.text.trim(),
                                                      _pass.text,
                                                      _name.text.trim(),
                                                    )
                                                  : await vm.loginEmail(
                                                      _email.text.trim(),
                                                      _pass.text,
                                                    );
                                              if (ok) await _saveRemembered();
                                              if (ok && context.mounted) {
                                                Navigator.pop(context);
                                              }
                                            },
                                      child: Ink(
                                        decoration: BoxDecoration(
                                          gradient: AppTheme.brandGradient,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFEC4899)
                                                  .withOpacity(0.36),
                                              blurRadius: 18,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        child: Center(
                                          child: vm.loading
                                              ? const SizedBox(
                                                  width: 22,
                                                  height: 22,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2.5,
                                                    color: Colors.white,
                                                  ),
                                                )
                                              : Text(
                                                  vm.isRegisterMode
                                                      ? 'Đăng ký'
                                                      : 'Đăng nhập',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 15.5,
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),

                                // ── Nút Tiếp tục với Google pill kính ──
                                SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      shape: const StadiumBorder(),
                                      side: BorderSide(
                                        color: dark
                                            ? Colors.white.withOpacity(0.28)
                                            : Colors.black.withOpacity(0.18),
                                      ),
                                      backgroundColor: dark
                                          ? Colors.white.withOpacity(0.05)
                                          : Colors.white.withOpacity(0.6),
                                    ),
                                    onPressed: vm.loading
                                        ? null
                                        : () async {
                                            final ok = await vm.loginGoogle();
                                            if (ok && context.mounted) {
                                              Navigator.pop(context);
                                            }
                                          },
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 22,
                                          height: 22,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: dark
                                                ? Colors.white.withOpacity(0.14)
                                                : Colors.black.withOpacity(0.08),
                                          ),
                                          alignment: Alignment.center,
                                          child: const Text(
                                            'G',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          'Tiếp tục với Google',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14.5,
                                            color: dark
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                if (!vm.isRegisterMode) ...[
                                  const SizedBox(height: 14),
                                  TextButton.icon(
                                    onPressed: () {
                                      _email.text = AdminCredentials.email;
                                      _pass.text = AdminCredentials.password;
                                      // Phải setState để TextField vẽ lại giá trị:
                                      // gán trực tiếp vào controller không tự thông
                                      // báo thay đổi cho widget, nên ô nhập vẫn
                                      // hiển thị placeholder và validate báo rỗng.
                                      setState(() {});
                                    },
                                    icon: const Icon(
                                      Icons.admin_panel_settings_rounded,
                                      size: 16,
                                      color: Colors.amberAccent,
                                    ),
                                    label: const Text(
                                      'Điền nhanh tài khoản Admin',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.amberAccent,
                                      ),
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      vm.isRegisterMode
                                          ? 'Đã có tài khoản? '
                                          : 'Chưa có tài khoản? ',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: dark
                                            ? Colors.white70
                                            : Colors.black54,
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: vm.toggleMode,
                                      child: Text(
                                        vm.isRegisterMode
                                            ? 'Đăng nhập'
                                            : 'Đăng ký',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFEC4899),
                                          decoration: TextDecoration.underline,
                                          decorationColor: Color(0xFFEC4899),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Chưa chạy backend vẫn dùng được nhạc offline trên máy.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: dark ? Colors.white54 : Colors.black45,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
