// The example supports Flutter 3.32 and later, so it keeps the Material
// library that ships with Flutter.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'test_ids.g.dart';

/// Initialization shared by the app and the tests' launch function.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
}

Future<void> main() async {
  await bootstrap();
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key, this.locale});

  final Locale? locale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scenario Patrol Example',
      locale: locale,
      // A signed-in session (set up by the tests' `signed_in` preset) skips
      // the login screen.
      home: Builder(
        builder: (context) => switch (Session.maybeOf(context)) {
          final session? => HomePage(email: session.email),
          null => const LoginPage(),
        },
      ),
    );
  }
}

/// The signed-in user, provided above the app.
class Session extends InheritedWidget {
  const Session({super.key, required this.email, required super.child});

  final String email;

  static Session? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Session>();

  @override
  bool updateShouldNotify(Session oldWidget) => email != oldWidget.email;
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _login() {
    if (_email.text.isEmpty) {
      setState(() => _error = 'Enter your email');
      return;
    }
    if (_password.text != 'secret') {
      setState(() => _error = 'Incorrect password');
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => HomePage(email: _email.text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Log in')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              key: TestIds.loginEmail,
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            TextField(
              key: TestIds.loginPassword,
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 16),
            if (_error != null) Text(_error!),
            ElevatedButton(
              key: TestIds.loginSubmit,
              onPressed: _login,
              child: const Text('Log in'),
            ),
          ],
        ),
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      body: Center(child: Text('Welcome, $email', key: TestIds.homeGreeting)),
    );
  }
}
