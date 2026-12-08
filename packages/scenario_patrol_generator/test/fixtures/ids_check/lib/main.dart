import 'package:flutter/material.dart';

import 'test_ids.g.dart';
import 'test_ids.g.dart' as ids;
import 'widgets/settings.dart';

void main() => runApp(const MaterialApp(home: LoginPage()));

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const TextField(key: TestIds.loginEmail),
        const TextField(key: Key('login_password')),
        ElevatedButton(
          key: ids.TestIds.loginSubmit,
          onPressed: () {},
          child: const Text('Log in'),
        ),
        const SettingsPage(),
      ],
    );
  }
}
