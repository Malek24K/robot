import 'package:flutter/material.dart';

IconData routineIcon(String action) => switch (action) {
  'wake' => Icons.wb_sunny_outlined,
  'sleep' => Icons.nightlight_outlined,
  'water' => Icons.water_drop_outlined,
  'notice' => Icons.notifications_none_outlined,
  _ => Icons.free_breakfast_outlined,
};
