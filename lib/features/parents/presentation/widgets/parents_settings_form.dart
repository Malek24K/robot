import 'package:flutter/material.dart';
import 'package:vimo/core/domain/value_objects/routine_time.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/theme/app_theme.dart';
import '../../domain/entities/parents_models.dart';
import 'parents_form_pair.dart';
import 'parents_profile_fields.dart';
import 'parents_time_fields.dart';

class ParentsSettingsForm extends StatefulWidget {
  const ParentsSettingsForm({
    super.key,
    required this.settings,
    required this.passiveBuzzer,
    required this.breakDurationSeconds,
    required this.busy,
    required this.onSave,
    required this.onDirtyChanged,
  });
  final KidsSettings settings;
  final bool passiveBuzzer, busy;
  final int breakDurationSeconds;
  final Future<bool?> Function(KidsSettings settings) onSave;
  final ValueChanged<bool> onDirtyChanged;

  @override
  ParentsSettingsFormState createState() => ParentsSettingsFormState();
}

class ParentsSettingsFormState extends State<ParentsSettingsForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _daily = TextEditingController();
  final _break = TextEditingController();
  final _startHour = TextEditingController();
  final _startMinute = TextEditingController();
  final _endHour = TextEditingController();
  final _endMinute = TextEditingController();
  late String _language;
  late bool _bedtime;
  late int _sound;
  late RoutinePeriod _startPeriod, _endPeriod;
  bool _dirty = false;

  List<TextEditingController> get _controllers => [
    _name,
    _age,
    _daily,
    _break,
    _startHour,
    _startMinute,
    _endHour,
    _endMinute,
  ];

  @override
  void initState() {
    super.initState();
    final value = widget.settings;
    _name.text = value.profile.name;
    _age.text = value.profile.age.toString();
    _daily.text = value.dailyMinutes.toString();
    _break.text = value.breakMinutes.toString();
    _language = value.profile.language;
    _bedtime = value.bedtimeEnabled;
    _sound = value.soundLevel;
    final start = RoutineTime.fromMinuteOfDay(value.bedtimeStart);
    final end = RoutineTime.fromMinuteOfDay(value.bedtimeEnd);
    _startHour.text = start.hour12.toString();
    _startMinute.text = start.minute.toString().padLeft(2, '0');
    _endHour.text = end.hour12.toString();
    _endMinute.text = end.minute.toString().padLeft(2, '0');
    _startPeriod = start.period;
    _endPeriod = end.period;
    for (final controller in _controllers) {
      controller.addListener(_changed);
    }
  }

  int? _time(
    TextEditingController hour,
    TextEditingController minute,
    RoutinePeriod period,
  ) => RoutineTime.tryCreate(
    hour12: int.tryParse(hour.text) ?? -1,
    minute: int.tryParse(minute.text) ?? -1,
    period: period,
  )?.minuteOfDay;

  bool get hasUnsavedChanges {
    final original = widget.settings;
    return _name.text.trim() != original.profile.name ||
        int.tryParse(_age.text) != original.profile.age ||
        _language != original.profile.language ||
        int.tryParse(_daily.text) != original.dailyMinutes ||
        int.tryParse(_break.text) != original.breakMinutes ||
        _bedtime != original.bedtimeEnabled ||
        _time(_startHour, _startMinute, _startPeriod) !=
            original.bedtimeStart ||
        _time(_endHour, _endMinute, _endPeriod) != original.bedtimeEnd ||
        _sound != original.soundLevel;
  }

  void _changed() {
    if (!mounted) return;
    final changed = hasUnsavedChanges;
    if (changed != _dirty) {
      setState(() => _dirty = changed);
      widget.onDirtyChanged(changed);
    }
  }

  void clearSensitive() {
    for (final controller in _controllers) {
      controller.clear();
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.removeListener(_changed);
      controller.dispose();
    }
    super.dispose();
  }

  Future<bool?> _save() async {
    if (!_form.currentState!.validate()) return false;
    final start = _time(_startHour, _startMinute, _startPeriod);
    final end = _time(_endHour, _endMinute, _endPeriod);
    if (_bedtime && start == end) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر بداية ونهاية مختلفتين لوقت النوم.')),
      );
      return false;
    }
    FocusScope.of(context).unfocus();
    return widget.onSave(
      KidsSettings(
        profile: ChildProfile(
          name: _name.text,
          age: int.parse(_age.text),
          language: _language,
        ),
        dailyMinutes: int.parse(_daily.text),
        breakMinutes: int.parse(_break.text),
        bedtimeEnabled: _bedtime,
        bedtimeStart: start ?? widget.settings.bedtimeStart,
        bedtimeEnd: end ?? widget.settings.bedtimeEnd,
        soundLevel: _sound,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !widget.busy;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel(
                  'ملف الطفل',
                  subtitle: 'الاسم والعمر ولغة شاشة فيمو.',
                ),
                ParentsProfileFields(
                  name: _name,
                  age: _age,
                  language: _language,
                  enabled: enabled,
                  onLanguage: (value) {
                    setState(() => _language = value);
                    _changed();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ProSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel(
                  'وقت اللعب والراحة',
                  subtitle: 'حدد الوقت اليومي، والفاصل بين الاستراحات.',
                ),
                ParentsFormPair(
                  first: NumberField(
                    key: const ValueKey('parents-daily-minutes'),
                    controller: _daily,
                    label: 'دقائق اليوم',
                    min: 15,
                    max: 1440,
                    enabled: enabled,
                  ),
                  second: NumberField(
                    key: const ValueKey('parents-break-minutes'),
                    controller: _break,
                    label: 'بين الاستراحات',
                    min: 30,
                    max: 45,
                    suffix: 'دقيقة',
                    enabled: enabled,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'مدة كل استراحة: ' +
                      (widget.breakDurationSeconds ~/ 60).toString() +
                      ' دقيقة. يحسب فيمو الوقت المتبقي ويحفظه.',
                  style: TextStyle(
                    color: context.vimo.muted,
                    fontSize: 12,
                    height: 1.7,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ProSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile.adaptive(
                  key: const ValueKey('parents-bedtime-enabled'),
                  contentPadding: EdgeInsets.zero,
                  value: _bedtime,
                  onChanged: enabled
                      ? (value) {
                          setState(() => _bedtime = value);
                          _changed();
                        }
                      : null,
                  title: const Text(
                    'وقت النوم',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
                  ),
                  subtitle: Text(
                    'تتوقف الألعاب خلال هذه الفترة.',
                    style: TextStyle(color: context.vimo.muted, height: 1.7),
                  ),
                ),
                if (_bedtime) ...[
                  const SizedBox(height: 18),
                  ParentsFormPair(
                    breakpoint: 720,
                    first: ParentsTimeFields(
                      label: 'بداية وقت النوم',
                      keyPrefix: 'parents-bedtime-start',
                      hour: _startHour,
                      minute: _startMinute,
                      period: _startPeriod,
                      enabled: enabled,
                      onPeriod: (value) {
                        setState(() => _startPeriod = value);
                        _changed();
                      },
                    ),
                    second: ParentsTimeFields(
                      label: 'نهاية وقت النوم',
                      keyPrefix: 'parents-bedtime-end',
                      hour: _endHour,
                      minute: _endMinute,
                      period: _endPeriod,
                      enabled: enabled,
                      onPeriod: (value) {
                        setState(() => _endPeriod = value);
                        _changed();
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '12 AM = منتصف الليل · 12 PM = الظهر\nيمكن أن تبدأ الفترة مساءً وتنتهي صباح اليوم التالي.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.vimo.muted,
                      fontSize: 11,
                      height: 1.8,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          ProSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionLabel(
                  'صوت وضع الأطفال',
                  subtitle: 'اختر المستوى المناسب.',
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final option in const [
                      (0, 'صامت', Icons.volume_off_outlined),
                      (1, 'هادئ', Icons.volume_down_outlined),
                      (2, 'معتدل', Icons.volume_up_outlined),
                    ])
                      ChoiceChip(
                        key: ValueKey('parents-sound-' + option.$1.toString()),
                        label: Text(option.$2),
                        avatar: Icon(option.$3, size: 19),
                        selected: _sound == option.$1,
                        onSelected: enabled
                            ? (_) {
                                setState(() => _sound = option.$1);
                                _changed();
                              }
                            : null,
                      ),
                  ],
                ),
                if (!widget.passiveBuzzer) ...[
                  const SizedBox(height: 14),
                  const Notice(
                    'ألحان KIDS غير متاحة مع نوع البازر المضبوط حاليًا على فيمو.',
                    icon: Icons.volume_off_outlined,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          ProButton(
            key: const ValueKey('parents-save'),
            label: 'حفظ الإعدادات على فيمو',
            icon: Icons.save_outlined,
            busy: widget.busy,
            onPressed: _dirty ? _save : null,
          ),
          const SizedBox(height: 10),
          Text(
            _dirty
                ? 'لديك تعديلات غير محفوظة.'
                : 'هذه الإعدادات هي آخر ما أكده فيمو.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _dirty ? context.vimo.warning : context.vimo.muted,
              height: 1.7,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
