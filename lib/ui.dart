import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

const appName = 'Daily Attendance Replica';
const blue = Color(0xff0752ad);
const surface = Color(0xfff7f7f7);
const shellSurface = Color(0xfff4f4f4);
const pale = Color(0xffe4edf8);
const ink = Color(0xff101010);
const muted = Color(0xff757575);
const green = Color(0xff4caf50);
const red = Color(0xfff44336);
const orange = Color(0xffff9800);
const lightBlue = Color(0xff2196f3);
const purple = Color(0xff8e339c);

const languages = <String, (String, String)>{
  'en': ('ENG', 'English'),
  'gu': ('ગુજરાતી', 'Gujarati'),
  'hi': ('हिंदी', 'Hindi'),
  'mr': ('मराठी', 'Marathi'),
  'pa': ('ਪੰਜਾਬੀ', 'Punjabi'),
  'bn': ('বাংলা', 'Bengali'),
  'ta': ('தமிழ்', 'Tamil'),
  'te': ('తెలుగు', 'Telugu'),
  'kn': ('ಕನ್ನಡ', 'Kannada'),
  'ml': ('മലയാളം', 'Malayalam'),
  'or': ('ଓଡ଼ିଆ', 'Odia'),
};

class Labels extends InheritedWidget {
  const Labels({
    super.key,
    required this.language,
    required this.ids,
    required this.translation,
    required super.child,
  });
  final String language;
  final Map<String, String> ids, translation;
  static Future<Map<String, String>> load(String language) async {
    final value =
        jsonDecode(await rootBundle.loadString('assets/lang/$language.json'))
            as Map<String, dynamic>;
    return {
      for (final entry in value.entries)
        if (entry.value is String) entry.key: entry.value as String,
    };
  }

  @override
  bool updateShouldNotify(Labels oldWidget) => language != oldWidget.language;
}

extension LanguageText on BuildContext {
  Labels? get labels => dependOnInheritedWidgetOfExactType<Labels>();
  String tr(String english) {
    final dictionary = labels;
    return dictionary?.translation[dictionary.ids[english
            .trim()
            .toLowerCase()]] ??
        english;
  }

  String formatDate(DateTime date, [String pattern = 'dd MMM yyyy']) {
    try {
      return DateFormat(pattern, labels?.language ?? 'en').format(date);
    } catch (_) {
      return DateFormat(pattern, 'en').format(date);
    }
  }
}

class NativeActions {
  static const channel = MethodChannel('daily_attendance/device');
  static Future<List<Map<String, String>>?> contacts() async {
    final results = await channel.invokeListMethod<dynamic>('contacts');
    return results?.map((row) => Map<String, String>.from(row as Map)).toList();
  }

  static Future<void> shareText(String text, {bool whatsapp = false}) async =>
      channel.invokeMethod<void>('shareText', {
        'text': text,
        'whatsapp': whatsapp,
      });
  static Future<List<String>> supportPhotos() async =>
      await channel.invokeListMethod<String>('supportPhotos') ?? const [];
  static Future<void> support(String message, List<String> photos) async =>
      channel.invokeMethod<void>('support', {
        'message': message,
        'photos': photos,
      });
  static Future<void> sharePdf(
    String name,
    List<Map<String, Object?>> pages,
  ) async =>
      channel.invokeMethod<void>('sharePdf', {'name': name, 'reports': pages});
  static Future<bool> exportBackup(String data, String password) async =>
      await channel.invokeMethod<bool>('exportBackup', {
        'data': data,
        'password': password,
      }) ??
      false;
  static Future<String?> importBackup(String password) async =>
      channel.invokeMethod<String>('importBackup', {'password': password});
}

ThemeData bookTheme() {
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: Color(0xffdedede)),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Poppins',
    fontFamilyFallback: const ['NotoSans', 'NotoDevanagari'],
    scaffoldBackgroundColor: surface,
    colorScheme: ColorScheme.fromSeed(
      seedColor: blue,
    ).copyWith(primary: blue, surface: Colors.white, error: red),
    appBarTheme: const AppBarTheme(
      backgroundColor: blue,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 56,
      titleSpacing: 0,
      elevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 18,
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: blue, width: 2),
      ),
      floatingLabelStyle: const TextStyle(color: blue),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

Widget title(String text, {double size = 18, Color color = blue}) => Text(
  text,
  style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w700),
);
BoxDecoration panel({Color color = Colors.white, double radius = 16}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x06000000),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    );
String friendlyError(Object error) => error is PlatformException
    ? error.message ?? 'Please try again.'
    : error is FormatException
    ? error.message
    : 'Something went wrong. Please try again.';
void notice(
  BuildContext context,
  String text, {
  SnackBarAction? action,
  bool floating = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(context.tr(text)),
        action: action,
        behavior: floating ? SnackBarBehavior.floating : null,
      ),
    );
}

const referenceSheetMotion = AnimationStyle(
  duration: Duration(milliseconds: 295),
);

Future<T?> sheet<T>(
  BuildContext context,
  Widget body, {
  EdgeInsets padding = const EdgeInsets.fromLTRB(20, 11, 20, 10),
  bool bottomSafeArea = true,
  Color? backgroundColor,
  double keyboardGap = 0,
  AnimationStyle? motion,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  barrierColor: Colors.black54,
  backgroundColor: backgroundColor,
  sheetAnimationStyle: motion,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
  ),
  builder: (context) => AnimatedPadding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    duration: const Duration(milliseconds: 130),
    child: SafeArea(
      top: false,
      bottom: bottomSafeArea,
      child: SingleChildScrollView(
        child: Padding(
          padding: MediaQuery.viewInsetsOf(context).bottom > 0
              ? padding.add(EdgeInsets.only(bottom: keyboardGap))
              : padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xffdedede),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 21),
              body,
            ],
          ),
        ),
      ),
    ),
  ),
);
Future<bool> confirm(
  BuildContext context,
  String heading,
  String message, {
  String action = 'Delete',
}) async =>
    await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (context) => AlertDialog(
        title: Text(context.tr(heading)),
        content: Text(context.tr(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr(action), style: const TextStyle(color: red)),
          ),
        ],
      ),
    ) ??
    false;

class BookButton extends StatelessWidget {
  const BookButton(
    this.label,
    this.onPressed, {
    super.key,
    this.icon,
    this.leading,
    this.color = blue,
    this.outlined = false,
    this.height = 48,
    this.fontSize = 15,
    this.fontWeight = FontWeight.w600,
    this.radius = 8,
    this.padding = 16,
    this.elevated = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Widget? leading;
  final Color color;
  final bool outlined, elevated;
  final double height, fontSize, radius, padding;
  final FontWeight fontWeight;
  @override
  Widget build(BuildContext context) {
    final contents = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null || leading != null) ...[
          leading ?? Icon(icon, size: fontSize + 2),
          const SizedBox(width: 8),
        ],
        Flexible(child: Text(context.tr(label), textAlign: TextAlign.center)),
      ],
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final common = TextStyle(
      fontFamily: 'Poppins',
      fontSize: fontSize,
      fontWeight: fontWeight,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: outlined
          ? OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                shape: shape,
                side: const BorderSide(color: Color(0xffdedede)),
                foregroundColor: const Color(0xff425b90),
                padding: EdgeInsets.symmetric(horizontal: padding, vertical: 7),
                textStyle: common,
              ),
              child: contents,
            )
          : ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                elevation: elevated ? 4 : 0,
                shadowColor: const Color(0x70547ca8),
                shape: shape,
                backgroundColor: color,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(horizontal: padding, vertical: 7),
                textStyle: common,
              ),
              child: contents,
            ),
    );
  }
}

class Input extends StatelessWidget {
  const Input(
    this.label, {
    super.key,
    this.initial,
    this.change,
    this.validate,
    this.icon,
    this.iconColor = blue,
    this.outlineColor,
    this.hint,
    this.keyboard,
    this.maxLines = 1,
    this.maxLength,
    this.autoFocus = false,
    this.secure = false,
  });
  final String label;
  final String? initial;
  final ValueChanged<String>? change;
  final FormFieldValidator<String>? validate;
  final IconData? icon;
  final Color iconColor;
  final Color? outlineColor;
  final String? hint;
  final TextInputType? keyboard;
  final int maxLines;
  final int? maxLength;
  final bool autoFocus, secure;
  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: initial,
    onChanged: change,
    validator: validate,
    keyboardType: keyboard,
    autofocus: autoFocus,
    obscureText: secure,
    maxLines: maxLines,
    maxLength: maxLength,
    style: const TextStyle(fontSize: 16),
    decoration: InputDecoration(
      labelText: context.tr(label),
      hintText: hint == null ? null : context.tr(hint!),
      counterText: '',
      enabledBorder: outlineColor == null
          ? null
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: outlineColor!),
            ),
      prefixIcon: icon == null ? null : Icon(icon, color: iconColor, size: 23),
    ),
  );
}

class Choices extends StatelessWidget {
  const Choices({
    super.key,
    required this.left,
    required this.right,
    required this.isRight,
    required this.change,
  });
  final String left, right;
  final bool isRight;
  final ValueChanged<bool> change;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: shellSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (final item in [(left, false), (right, true)])
          Expanded(
            child: InkWell(
              onTap: () => change(item.$2),
              borderRadius: BorderRadius.circular(9),
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
                decoration: BoxDecoration(
                  color: isRight == item.$2 ? blue : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  context.tr(item.$1),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isRight == item.$2 ? Colors.white : muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class MonthBar extends StatelessWidget {
  const MonthBar(
    this.month,
    this.change, {
    super.key,
    this.allowNext = true,
    this.shadow = true,
  });
  final DateTime month;
  final ValueChanged<int> change;
  final bool allowNext, shadow;
  @override
  Widget build(BuildContext context) => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 17),
    decoration: shadow ? panel() : null,
    child: Row(
      children: [
        _arrow(context, -1, true),
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: title(context.formatDate(month, 'MMMM yyyy'), size: 16),
            ),
          ),
        ),
        _arrow(context, 1, allowNext),
      ],
    ),
  );
  Widget _arrow(BuildContext context, int delta, bool enabled) => IconButton(
    tooltip: context.tr(delta < 0 ? 'Previous month' : 'Next month'),
    color: blue,
    onPressed: enabled ? () => change(delta) : null,
    style: IconButton.styleFrom(
      backgroundColor: enabled ? pale : Colors.transparent,
      fixedSize: const Size.square(36),
    ),
    icon: Icon(delta < 0 ? Icons.chevron_left : Icons.chevron_right, size: 22),
  );
}

class SummaryTile extends StatelessWidget {
  const SummaryTile(
    this.label,
    this.value,
    this.icon,
    this.color, {
    super.key,
    this.height = 82,
    this.valueSize = 14,
    this.labelSize = 10,
  });
  final String label, value;
  final IconData icon;
  final Color color;
  final double height, valueSize, labelSize;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: panel(),
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: title(value, color: color, size: valueSize),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            context.tr(label),
            style: TextStyle(color: muted, fontSize: labelSize),
          ),
        ),
      ],
    ),
  );
}

Future<DateTime?> pickDate(
  BuildContext context,
  DateTime current, {
  DateTime? lastDate,
}) => showDatePicker(
  context: context,
  barrierColor: Colors.black54,
  initialDate: current,
  firstDate: DateTime(2000),
  lastDate: lastDate ?? DateTime(2100, 12, 31),
);
Widget dateField(
  BuildContext context,
  String? label,
  DateTime date,
  VoidCallback onTap, {
  bool ledgerStyle = false,
}) => InkWell(
  onTap: onTap,
  borderRadius: BorderRadius.circular(12),
  child: InputDecorator(
    decoration: InputDecoration(
      prefixIcon: Icon(
        ledgerStyle
            ? Icons.calendar_today_rounded
            : Icons.calendar_today_outlined,
        color: ledgerStyle ? const Color(0xff9e9e9e) : blue,
      ),
      labelText: label == null ? null : context.tr(label),
      contentPadding: ledgerStyle
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 18.5)
          : null,
    ),
    child: Text(
      context.formatDate(date),
      style: TextStyle(
        fontSize: ledgerStyle ? 16 : 14,
        fontWeight: FontWeight.w500,
      ),
    ),
  ),
);
