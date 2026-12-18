import '../../domain/entities/shop_models.dart';

const shopCatalog = <ShopProduct>[
  ShopProduct(
    id: 'vimo_robot',
    title: 'فيمو',
    description: 'فيمو بلونه الأبيض العاجي، مع إضافات تختارها على ذوقك.',
    isBase: true,
  ),
  ShopProduct(
    id: 'headset',
    title: 'سماعة رأس',
    description:
        'إضافة للزينة قابلة للتخصيص بالألوان. لا تحتوي على سماعات صوتية.',
  ),
  ShopProduct(
    id: 'camping_backpack',
    title: 'حقيبة رحلات',
    description: 'حقيبة بطابع الرحلات مع لفافة صغيرة لإطلالة المستكشف.',
  ),
  ShopProduct(
    id: 'backpack',
    title: 'حقيبة',
    description: 'حقيبة يومية بسيطة مع غطاء وحزام بلونك المفضل.',
  ),
  ShopProduct(
    id: 'phone_holder',
    title: 'حاملة',
    description: 'قاعدة عرض لفيمو على المكتب، بلون تختاره ليناسب إضافاتك.',
  ),
  ShopProduct(
    id: 'head_bow',
    title: 'فيونكة',
    description: 'فيونكة أعلى الرأس بلمسة لطيفة ولون تختاره.',
  ),
  ShopProduct(
    id: 'necktie',
    title: 'ربطة عنق',
    description: 'ربطة أنيقة لمقدمة فيمو، متاحة بكل الألوان المعروضة.',
  ),
  ShopProduct(
    id: 'boots',
    title: 'حذاء',
    description: 'زوج حذاء لفيمو. اختر اللون ثم أضف عدد الأزواج الذي تريده.',
  ),
];

const shopBasicColors = <ShopColor>[
  ShopColor(name: 'أبيض', argb: 0xFFF7F5F0),
  ShopColor(name: 'أسود', argb: 0xFF292B32),
  ShopColor(name: 'رمادي', argb: 0xFF9296A2),
  ShopColor(name: 'أحمر', argb: 0xFFDF4D59),
  ShopColor(name: 'برتقالي', argb: 0xFFF08A45),
  ShopColor(name: 'أصفر', argb: 0xFFF3C84B),
  ShopColor(name: 'أخضر', argb: 0xFF48A776),
  ShopColor(name: 'زيتي', argb: 0xFF8B9A6D),
  ShopColor(name: 'أزرق', argb: 0xFF4C82D6),
  ShopColor(name: 'كحلي', argb: 0xFF343F71),
  ShopColor(name: 'سماوي', argb: 0xFF57C7D4),
  ShopColor(name: 'بنفسجي', argb: 0xFF6959C8),
  ShopColor(name: 'ليلكي', argb: 0xFFB899DF),
  ShopColor(name: 'زهري', argb: 0xFFEB8DB6),
  ShopColor(name: 'بني', argb: 0xFF95684F),
  ShopColor(name: 'بيج', argb: 0xFFD4BA96),
];
