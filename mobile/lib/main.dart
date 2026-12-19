
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final phone = TextEditingController();
  final email = TextEditingController();
  final emailOtp = TextEditingController();

  bool otpSent = false;
  bool busy = false;
  String message = '';

  String normalizePhone(String value) {
    String number = value.trim().replaceAll(RegExp(r'[\s-]'), '');

    if (number.startsWith('+')) return number;
    if (number.startsWith('91') && number.length == 12) {
      return '+$number';
    }

    return '+91$number';
  }

  Future<void> sendEmailOtp() async {
    setState(() {
      busy = true;
      message = '';
    });

    try {
      final mobile = normalizePhone(phone.text);
      final emailAddress = email.text.trim().toLowerCase();

      if (!RegExp(r'^\+91[6-9]\d{9}$').hasMatch(mobile)) {
        throw Exception('Enter a valid Indian mobile number.');
      }

      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
          .hasMatch(emailAddress)) {
        throw Exception('Enter a valid email address.');
      }

      // Email OTP only. Phone number is not OTP verified.
      await supabase.auth.signInWithOtp(
        email: emailAddress,
        shouldCreateUser: true,
        data: {
          'phone': mobile,
        },
      );

      if (!mounted) return;

      setState(() {
        phone.text = mobile;
        email.text = emailAddress;
        otpSent = true;
        message = 'Email OTP sent. Please check your inbox and spam folder.';
      });
    } catch (e) {
      if (mounted) {
        setState(() => message = 'OTP sending failed: $e');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verifyEmailOtp() async {
    setState(() {
      busy = true;
      message = '';
    });

    try {
      final emailAddress = email.text.trim().toLowerCase();
      final mobile = normalizePhone(phone.text);
      final token = emailOtp.text.trim();

      if (!RegExp(r'^\d{6}$').hasMatch(token)) {
        throw Exception('Enter the 6-digit email OTP.');
      }

      final response = await supabase.auth.verifyOTP(
        email: emailAddress,
        token: token,
        type: OtpType.email,
      );

      final user = response.user;

      if (user == null || user.emailConfirmedAt == null) {
        throw Exception('Email verification was not completed.');
      }

      // Save mobile number without mobile OTP verification.
      await supabase.from('profiles').upsert({
        'id': user.id,
        'email': emailAddress,
        'phone': mobile,
      });

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomePage()),
      );
    } catch (e) {
      if (mounted) {
        setState(() => message = 'Verification failed: $e');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    phone.dispose();
    email.dispose();
    emailOtp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.local_taxi,
                size: 64,
                color: Color(0xff087f70),
              ),
              const SizedBox(height: 10),
              const Text(
                'FAIRGO',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                'Know Your Fare. Travel Fair.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 30),

              TextField(
                controller: phone,
                enabled: !otpSent && !busy,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile Number',
                  hintText: '+919876543210',
                  prefixIcon: Icon(Icons.phone_android),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),

              TextField(
                controller: email,
                enabled: !otpSent && !busy,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  prefixIcon: Icon(Icons.email),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),

              if (!otpSent)
                FilledButton(
                  onPressed: busy ? null : sendEmailOtp,
                  child: Text(
                    busy ? 'Please wait...' : 'Send Email OTP',
                  ),
                ),

              if (otpSent) ...[
                const Text(
                  'Enter the 6-digit OTP sent to your email.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emailOtp,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Email OTP',
                    prefixIcon: Icon(Icons.lock),
                    border: OutlineInputBorder(),
                  ),
                ),
                FilledButton(
                  onPressed: busy ? null : verifyEmailOtp,
                  child: Text(
                    busy ? 'Please wait...' : 'Verify Email & Continue',
                  ),
                ),
                TextButton(
                  onPressed: busy ? null : sendEmailOtp,
                  child: const Text('Resend Email OTP'),
                ),
              ],

              if (message.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                ),
              ],

              const SizedBox(height: 20),
              const Text(
                'Email verification is mandatory. '
                'Mobile number is collected but not OTP verified.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
