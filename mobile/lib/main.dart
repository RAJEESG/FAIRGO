
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'config.dart';

final supabase = Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );

  runApp(const FairGoApp());
}

class FairGoApp extends StatelessWidget {
  const FairGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;

    final isFullyVerified = user != null &&
        user.phoneConfirmedAt != null &&
        user.emailConfirmedAt != null;

    return MaterialApp(
      title: 'FAIRGO',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xff087f70),
        useMaterial3: true,
      ),
      home: isFullyVerified ? const HomePage() : const LoginPage(),
    );
  }
}

// ================= LOGIN PAGE =================

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final phone = TextEditingController();
  final phoneOtp = TextEditingController();
  final email = TextEditingController();
  final emailOtp = TextEditingController();

  bool phoneOtpSent = false;
  bool phoneVerified = false;
  bool emailOtpSent = false;
  bool busy = false;

  String message = '';

  @override
  void initState() {
    super.initState();

    final user = supabase.auth.currentUser;

    if (user != null && user.phoneConfirmedAt != null) {
      phoneVerified = true;
      phone.text = user.phone ?? '';
      email.text = user.email ?? '';
    }
  }

  String normalizePhone(String value) {
    String number = value.trim().replaceAll(RegExp(r'[\s-]'), '');

    if (number.startsWith('+')) {
      return number;
    }

    if (number.startsWith('91') && number.length == 12) {
      return '+$number';
    }

    return '+91$number';
  }

  Future<void> sendPhoneOtp() async {
    setState(() {
      busy = true;
      message = '';
    });

    try {
      final number = normalizePhone(phone.text);

      if (!RegExp(r'^\+91[6-9]\d{9}$').hasMatch(number)) {
        throw Exception('Enter a valid Indian mobile number.');
      }

      phone.text = number;

      await supabase.auth.signInWithOtp(
        phone: number,
        shouldCreateUser: true,
      );

      setState(() {
        phoneOtpSent = true;
        message = 'WhatsApp OTP sent. Please check your WhatsApp.';
      });
    } catch (e) {
      setState(() => message = 'OTP sending failed: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  Future<void> verifyPhoneOtp() async {
    setState(() {
      busy = true;
      message = '';
    });

    try {
      final number = normalizePhone(phone.text);

      await supabase.auth.verifyOTP(
        phone: number,
        token: phoneOtp.text.trim(),
        type: OtpType.sms,
      );

      setState(() {
        phoneVerified = true;
        message = 'Mobile number verified successfully!';
      });
    } catch (e) {
      setState(() => message = 'Phone verification failed: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  Future<void> sendEmailOtp() async {
    setState(() {
      busy = true;
      message = '';
    });

    try {
      final emailAddress = email.text.trim();

      if (emailAddress.isEmpty ||
          !emailAddress.contains('@') ||
          !emailAddress.contains('.')) {
        throw Exception('Enter a valid email address.');
      }

      if (supabase.auth.currentUser == null) {
        throw Exception('Please verify your mobile number first.');
      }

      await supabase.auth.updateUser(
        UserAttributes(email: emailAddress),
      );

      setState(() {
        emailOtpSent = true;
        message = 'Email verification OTP sent. Check your inbox and spam.';
      });
    } catch (e) {
      setState(() => message = 'Email OTP sending failed: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  Future<void> verifyEmailOtp() async {
    setState(() {
      busy = true;
      message = '';
    });

    try {
      final emailAddress = email.text.trim();

      await supabase.auth.verifyOTP(
        email: emailAddress,
        token: emailOtp.text.trim(),
        type: OtpType.emailChange,
      );

      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('User session not found. Please login again.');
      }

      await supabase.from('profiles').upsert({
        'id': user.id,
        'email': emailAddress,
        'phone': phone.text.trim(),
      });

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomePage()),
      );
    } catch (e) {
      setState(() => message = 'Email verification failed: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    phone.dispose();
    phoneOtp.dispose();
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

              // PHONE NUMBER

              TextField(
                controller: phone,
                enabled: !phoneVerified && !phoneOtpSent,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile Number',
                  hintText: '+919876543210',
                  prefixIcon: Icon(Icons.phone_android),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 12),

              if (!phoneVerified && !phoneOtpSent)
                FilledButton(
                  onPressed: busy ? null : sendPhoneOtp,
                  child: Text(
                    busy ? 'Please wait...' : 'Send WhatsApp OTP',
                  ),
                ),

              if (phoneOtpSent && !phoneVerified) ...[
                TextField(
                  controller: phoneOtp,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp OTP',
                    prefixIcon: Icon(Icons.lock),
                    border: OutlineInputBorder(),
                  ),
                ),

                const SizedBox(height: 10),

                FilledButton(
                  onPressed: busy ? null : verifyPhoneOtp,
                  child: Text(
                    busy ? 'Please wait...' : 'Verify Mobile OTP',
                  ),
                ),

                TextButton(
                  onPressed: busy ? null : sendPhoneOtp,
                  child: const Text('Resend OTP'),
                ),
              ],

              if (phoneVerified) ...[
                const SizedBox(height: 8),
                const Text(
                  '✓ Mobile number verified',
                  style: TextStyle(
                    color: Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const Divider(height: 30),

                // EMAIL

                TextField(
                  controller: email,
                  enabled: !emailOtpSent,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email Address',
                    prefixIcon: Icon(Icons.email),
                    border: OutlineInputBorder(),
                  ),
                ),

                const SizedBox(height: 12),

                if (!emailOtpSent)
                  FilledButton(
                    onPressed: busy ? null : sendEmailOtp,
                    child: Text(
                      busy ? 'Please wait...' : 'Send Email OTP',
                    ),
                  ),

                if (emailOtpSent) ...[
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

                  const SizedBox(height: 10),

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
              ],

              if (message.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13),
                ),
              ],

              const SizedBox(height: 20),

              const Text(
                'Your mobile number and email address must both be verified to use FAIRGO.',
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

// ================= HOME PAGE =================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final categories = [
    'auto',
    'taxi',
    'bike_taxi',
    'bus',
    'lorry',
    'other'
  ];

  String vehicle = 'auto';

  bool tracking = false;
  bool loading = false;

  Position? start;
  Position? latest;

  StreamSubscription<Position>? subscription;

  double travelledKm = 0;
  DateTime? startedAt;

  String status = 'Ready to start';

  Map<String, dynamic>? fare;

  Future<bool> ensureLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      setState(() => status = 'Please enable location services.');
      return false;
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      setState(() => status = 'Location permission is required.');
      return false;
    }

    return true;
  }

  Future<void> startTrip() async {
    if (!await ensureLocation()) return;

    final p = await Geolocator.getCurrentPosition();

    setState(() {
      start = p;
      latest = p;
      travelledKm = 0;
      startedAt = DateTime.now();
      tracking = true;
      fare = null;
      status = 'Journey in progress';
    });

    subscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 5,
      ),
    ).listen((p) {
      if (latest != null) {
        travelledKm += Geolocator.distanceBetween(
              latest!.latitude,
              latest!.longitude,
              p.latitude,
              p.longitude,
            ) /
            1000;
      }

      setState(() {
        latest = p;
      });
    });
  }

  Future<void> stopTrip() async {
    if (!tracking || start == null || latest == null) return;

    await subscription?.cancel();

    setState(() {
      tracking = false;
      loading = true;
      status = 'Calculating fare...';
    });

    try {
      final result = await supabase.functions.invoke(
        'calculate-fare',
        body: {
          'vehicle_category': vehicle,
          'country_code': 'IN',
          'state_code': 'KL',
          'city_code': null,
          'distance_km': travelledKm,
          'waiting_minutes': 0,
          'started_at': startedAt!.toUtc().toIso8601String(),
          'ended_at': DateTime.now().toUtc().toIso8601String(),
        },
      );

      fare = Map<String, dynamic>.from(result.data);

      await supabase.from('trips').insert({
        'user_id': supabase.auth.currentUser!.id,
        'vehicle_category': vehicle,
        'start_lat': start!.latitude,
        'start_lng': start!.longitude,
        'end_lat': latest!.latitude,
        'end_lng': latest!.longitude,
        'distance_km': travelledKm,
        'started_at': startedAt!.toUtc().toIso8601String(),
        'ended_at': DateTime.now().toUtc().toIso8601String(),
        'fare_result': fare,
      });

      setState(() => status = 'Journey completed');
    } catch (e) {
      setState(() => status = 'Fare unavailable: $e');
    } finally {
      setState(() => loading = false);
    }
  }

  Future<void> signOut() async {
    await supabase.auth.signOut();

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
  }

  @override
  void dispose() {
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('FAIRGO'),
        actions: [
          IconButton(
            onPressed: signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),

      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(
            status,
            style: Theme.of(context).textTheme.titleMedium,
          ),

          const SizedBox(height: 16),

          DropdownButtonFormField<String>(
            value: vehicle,
            decoration: const InputDecoration(
              labelText: 'Vehicle type',
              border: OutlineInputBorder(),
            ),
            items: categories
                .map(
                  (v) => DropdownMenuItem(
                    value: v,
                    child: Text(v.replaceAll('_', ' ').toUpperCase()),
                  ),
                )
                .toList(),
            onChanged: tracking
                ? null
                : (v) => setState(() => vehicle = v ?? 'auto'),
          ),

          const SizedBox(height: 20),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  const Text('GPS distance travelled'),
                  Text(
                    '${travelledKm.toStringAsFixed(3)} km',
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (tracking && startedAt != null)
                    Text(
                      'Started ${DateFormat('hh:mm a').format(startedAt!)}',
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: loading
                ? null
                : tracking
                    ? stopTrip
                    : startTrip,
            icon: Icon(
              tracking ? Icons.stop : Icons.play_arrow,
            ),
            label: Text(
              tracking
                  ? 'END JOURNEY & CALCULATE'
                  : 'START JOURNEY',
            ),
          ),

          if (fare != null)
            Card(
              margin: const EdgeInsets.only(top: 20),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'FARE ESTIMATE',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${fare!['currency'] ?? 'INR'} ${fare!['total'] ?? '--'}',
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Rule status: ${fare!['rule_status'] ?? 'unknown'}',
                    ),
                    Text(
                      'Breakdown: ${fare!['breakdown'] ?? {}}',
                    ),
                    const Text(
                      'Estimate only. Confirm actual meter/legal charges with the operator.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          const Text(
            'Note: This MVP measures GPS path distance. '
            'It does not yet use a road-routing API or background tracking '
            'when the app is closed.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}
