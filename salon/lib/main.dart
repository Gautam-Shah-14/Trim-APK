import 'package:flutter/material.dart';

import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AppDeps.init();
  runApp(const TrimSalonApp());
}
