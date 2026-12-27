import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final tilesEnabledProvider = StateProvider<bool>((ref) => true);

/// null ise karolar OpenStreetMap'ten indirilir; testler kendi kaynağını verir.
final tileProviderProvider = Provider<TileProvider?>((ref) => null);
