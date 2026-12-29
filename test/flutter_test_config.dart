import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Les essais lisent l'app en français et en clair, comme sur un téléphone d'ici.
Future<void> testExecutable(FutureOr<void> Function() essais) async {
  final tel = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
  await initializeDateFormatting('en');
  setUp(() {
    tel
      ..localeTestValue = const Locale('fr')
      ..localesTestValue = const [Locale('fr')];
  });
  await essais();
}
