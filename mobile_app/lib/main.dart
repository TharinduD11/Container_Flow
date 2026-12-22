import 'package:flutter/material.dart';

import 'screens/approval_screen.dart';
import 'screens/login_screen.dart';
import 'services/api.dart';
import 'services/phone_alerts.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PhoneAlerts.init();
  final loggedIn = await Api.hasSavedLogin();
  runApp(ContainerFlowApp(loggedIn: loggedIn));
}

class ContainerFlowApp extends StatelessWidget {
  const ContainerFlowApp({super.key, required this.loggedIn});
  final bool loggedIn;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ContainerFlow',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // A saved login opens the driver's status screen; otherwise sign in
      home: loggedIn ? const ApprovalScreen() : const LoginScreen(),
    );
  }
}
