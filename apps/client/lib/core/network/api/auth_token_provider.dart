import 'package:flutter_riverpod/flutter_riverpod.dart';

final authTokenProvider = StateProvider<String?>((ref) => null);

final authSessionExpiredCountProvider = StateProvider<int>((ref) => 0);
