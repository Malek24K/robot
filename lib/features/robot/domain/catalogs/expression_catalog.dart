/// Protocol IDs stay separate from Arabic presentation labels.
/// Listening is intentionally hidden; both 15- and 16-face firmware expose
/// the remaining animated expressions. Legacy command IDs remain unchanged.
class RobotExpression {
  const RobotExpression(this.id, this.label);
  final String id;
  final String label;
}

abstract final class ExpressionCatalog {
  static const animated = <RobotExpression>[
    RobotExpression('neutral', 'طبيعي'),
    RobotExpression('happy', 'سعيد'),
    RobotExpression('laugh', 'يضحك'),
    RobotExpression('wink', 'غمزة'),
    RobotExpression('love', 'محبة'),
    RobotExpression('excited', 'متحمّس'),
    RobotExpression('surprised', 'متفاجئ'),
    RobotExpression('sad', 'حزين'),
    RobotExpression('cry', 'يبكي'),
    RobotExpression('angry', 'معصّب'),
    RobotExpression('suspicious', 'مستغرب'),
    RobotExpression('sleepy', 'نعسان'),
    RobotExpression('sleep_face', 'أنميشن النوم'),
    RobotExpression('dizzy', 'دايخ'),
    RobotExpression('focus', 'مركّز'),
  ];
  static const legacy = <RobotExpression>[
    RobotExpression('neutral', 'طبيعي'),
    RobotExpression('smile', 'سعيد'),
    RobotExpression('heart', 'محبة'),
    RobotExpression('blink', 'غمزة'),
    RobotExpression('sad', 'حزين'),
    RobotExpression('angry', 'معصّب'),
  ];

  static List<RobotExpression> forCapabilities(int animationCount) =>
      animationCount >= animated.length ? animated : legacy;
}
