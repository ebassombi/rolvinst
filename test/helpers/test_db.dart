import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:drift/native.dart';

AppDatabase createTestDb() => AppDatabase.forTesting(NativeDatabase.memory());
