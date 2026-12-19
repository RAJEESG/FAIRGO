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
  Widget build(BuildContext context) => MaterialApp(
        title: 'FAIRGO',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: const Color(0xff087f70),
          useMaterial3: true,
        ),
        home: const AuthGate(),
      );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: supabase.auth.onAuthStateChange,
        builder: (context, snapshot) {
          final user = supabase.auth.currentUser;
          if (user != null && user.emailConfirmedAt != null) {
            return const HomePage();
          }
          return const LoginPage();
        },
      );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final phone = TextEditingController();
  final otp = TextEditingController();
  bool sent = false;
  bool busy = false;
  String message = '';

  String normalizePhone(String value) {
    final number = value.trim().replaceAll(RegExp(r'[\s-]'), '');
    if (number.startsWith('+')) return number;
    if (number.startsWith('91') && number.length == 12) return '+$number';
    return '+91$number';
  }

  Future<void> sendOtp() async {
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
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(emailAddress)) {
        throw Exception('Enter a valid email address.');
      }

      await supabase.auth.signInWithOtp(
        email: emailAddress,
        shouldCreateUser: true,
        data: {'phone': mobile},
      );

      if (!mounted) return;
      setState(() {
        phone.text = mobile;
        email.text = emailAddress;
        sent = true;
        message = 'Email OTP sent. Check your inbox and spam folder.';
      });
    } catch (e) {
      if (mounted) setState(() => message = 'Could not send OTP: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verifyOtp() async {
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final emailAddress = email.text.trim().toLowerCase();
      final mobile = normalizePhone(phone.text);
      final token = otp.text.trim();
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
      if (mounted) setState(() => message = 'Verification failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    email.dispose();
    phone.dispose();
    otp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.local_taxi,
                    size: 64, color: Color(0xff087f70)),
                const SizedBox(height: 10),
                const Text('FAIRGO',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 32, fontWeight: FontWeight.bold)),
                const Text('Know Your Fare. Travel Fair.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 28),
                TextField(
                  controller: phone,
                  enabled: !sent && !busy,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile number',
                    hintText: '+919876543210',
                    prefixIcon: Icon(Icons.phone_android),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: email,
                  enabled: !sent && !busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.email),
                    border: OutlineInputBorder(),
                  ),
                ),
                if (sent) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: otp,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Email OTP',
                      prefixIcon: Icon(Icons.lock),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : (sent ? verifyOtp : sendOtp),
                  child: Text(busy
                      ? 'Please wait...'
                      : sent
                          ? 'Verify Email & Continue'
                          : 'Send Email OTP'),
                ),
                if (sent)
                  TextButton(
                    onPressed: busy ? null : sendOtp,
                    child: const Text('Resend Email OTP'),
                  ),
                if (message.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(message, textAlign: TextAlign.center),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Email verification is required. Mobile number is collected '
                  'and saved, but is not OTP verified.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  final categories = ['auto', 'taxi', 'bike_taxi', 'bus', 'lorry', 'other'];
  String vehicle = 'auto';
  bool tracking = false, loading = false;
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
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      setState(() => status = 'Location permission is required.');
      return false;
    }
    return true;
  }

  Future<void> startTrip() async {
    if (!await ensureLocation()) return;
    final p = await Geolocator.getCurrentPosition();
    setState(() {
      start = p; latest = p; travelledKm = 0; startedAt = DateTime.now();
      tracking = true; fare = null; status = 'Journey in progress';
    });
    subscription = Geolocator.getPositionStream(locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 5,
    )).listen((p) {
      if (latest != null) travelledKm += Geolocator.distanceBetween(
        latest!.latitude, latest!.longitude, p.latitude, p.longitude) / 1000;
      setState(() { latest = p; });
    });
  }

  Future<void> stopTrip() async {
    if (!tracking || start == null || latest == null) return;
    await subscription?.cancel();
    setState(() { tracking = false; loading = true; status = 'Calculating fare...'; });
    try {
      final result = await supabase.functions.invoke('calculate-fare', body: {
        'vehicle_category': vehicle,
        'country_code': 'IN',
        'state_code': 'KL',
        'city_code': null,
        'distance_km': travelledKm,
        'waiting_minutes': 0,
        'started_at': startedAt!.toUtc().toIso8601String(),
        'ended_at': DateTime.now().toUtc().toIso8601String(),
      });
      fare = Map<String, dynamic>.from(result.data);
      await supabase.from('trips').insert({
        'user_id': supabase.auth.currentUser!.id,
        'vehicle_category': vehicle,
        'start_lat': start!.latitude, 'start_lng': start!.longitude,
        'end_lat': latest!.latitude, 'end_lng': latest!.longitude,
        'distance_km': travelledKm,
        'started_at': startedAt!.toUtc().toIso8601String(),
        'ended_at': DateTime.now().toUtc().toIso8601String(),
        'fare_result': fare,
      });
      setState(() => status = 'Journey completed');
    } catch (e) { setState(() => status = 'Fare unavailable: $e'); }
    finally { setState(() => loading = false); }
  }

  Future<void> signOut() async {
    await supabase.auth.signOut();
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginPage()));
  }

  @override
  void dispose() { subscription?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('FAIRGO'), actions: [IconButton(onPressed: signOut, icon: const Icon(Icons.logout))]),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      Text(status, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        value: vehicle,
        decoration: const InputDecoration(labelText: 'Vehicle type', border: OutlineInputBorder()),
        items: categories.map((v) => DropdownMenuItem(value: v, child: Text(v.replaceAll('_', ' ').toUpperCase()))).toList(),
        onChanged: tracking ? null : (v) => setState(() => vehicle = v ?? 'auto'),
      ),
      const SizedBox(height: 20),
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
        const Text('GPS distance travelled'),
        Text('${travelledKm.toStringAsFixed(3)} km', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
        if (tracking && startedAt != null) Text('Started ${DateFormat('hh:mm a').format(startedAt!)}'),
      ]))),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: loading ? null : tracking ? stopTrip : startTrip,
        icon: Icon(tracking ? Icons.stop : Icons.play_arrow),
        label: Text(tracking ? 'END JOURNEY & CALCULATE' : 'START JOURNEY'),
      ),
      if (fare != null) Card(margin: const EdgeInsets.only(top: 20), child: Padding(padding: const EdgeInsets.all(16), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('FARE ESTIMATE', style: TextStyle(fontWeight: FontWeight.bold)),
          Text('${fare!['currency'] ?? 'INR'} ${fare!['total'] ?? '--'}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
          Text('Rule status: ${fare!['rule_status'] ?? 'unknown'}'),
          Text('Breakdown: ${fare!['breakdown'] ?? {}}'),
          const Text('Estimate only. Confirm actual meter/legal charges with the operator.', style: TextStyle(fontSize: 12)),
        ],
      ))),
      const SizedBox(height: 12),
      const Text('Note: This MVP measures GPS path distance. It does not yet use a road-routing API or background tracking when the app is closed.', style: TextStyle(fontSize: 12, color: Colors.grey)),
    ]),
  );
}
