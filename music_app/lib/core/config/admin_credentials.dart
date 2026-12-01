/// Tài khoản admin dùng để test (điền nhanh ở màn đăng nhập và khi upload).
/// Chỉ dùng cho môi trường dev/test, không phải tài khoản production.
class AdminCredentials {
  AdminCredentials._();

  static const String email = 'admin@wavebox.com';
  static const String password = 'Test@12345';
}
