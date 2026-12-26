
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
/// Shell tab requested from a pushed section's bottom navigation.
/// 0 Home, 1 School, 2 Class, 3 Chats, 4 Profile (Friends is inside
/// Profile, never a bottom tab).
final shellTab = ValueNotifier<int>(0);
class MsColors {
  static const black = Color(0xFF0B0B0B);
  static const white = Colors.white;
  static const yellow = Color(0xFFFFC531);
  static const red = Color(0xFFFF4D4D);
  static const green = Color(0xFF22C55E);
  static const pink = Color(0xFFFF4FA3);
  static const grey = Color(0xFFF4F4F5);
  static const line = Color(0xFFE7E7EA);
  static const muted = Color(0xFF6B7280);
}
ThemeData msTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme(brightness:b,
      primary: dark ? MsColors.white : MsColors.black,
      onPrimary: dark ? MsColors.black : MsColors.white,
      secondary: MsColors.yellow, onSecondary: MsColors.black,
      tertiary: MsColors.green, onTertiary: MsColors.white,
      error: MsColors.red, onError: MsColors.white,
      surface: dark ? const Color(0xFF111111) : MsColors.white,
      onSurface: dark ? MsColors.white : MsColors.black);
  return ThemeData(useMaterial3:true, brightness:b, colorScheme:scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF0B0B0B) : MsColors.white,
    appBarTheme: AppBarTheme(backgroundColor: dark ? const Color(0xFF0B0B0B) : MsColors.white,
      foregroundColor: dark ? Colors.white : MsColors.black, elevation:0, scrolledUnderElevation:0),
    cardTheme: CardThemeData(elevation:0, margin:EdgeInsets.zero,
      color: dark ? const Color(0xFF171717) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: dark ? const Color(0xFF2A2A2A) : MsColors.line))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      backgroundColor: dark ? Colors.white : MsColors.black,
      foregroundColor: dark ? Colors.black : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.symmetric(vertical:14))),
    inputDecorationTheme: InputDecorationTheme(filled:true,
      fillColor: dark ? const Color(0xFF1E1E1E) : MsColors.grey,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF111111) : Colors.white,
      indicatorColor: MsColors.yellow, labelTextStyle: WidgetStateProperty.resolveWith((s)=>TextStyle(fontWeight:s.contains(WidgetState.selected)?FontWeight.w800:FontWeight.w600,color:dark?MsColors.white:MsColors.black))),
    drawerTheme: DrawerThemeData(backgroundColor: dark ? const Color(0xFF111111) : Colors.white),
  );
}
/// Persisted app settings: theme and Lite media rules.
class AppSettings extends ChangeNotifier {
  static final AppSettings instance = AppSettings._();
  AppSettings._();
  String themeChoice = 'auto'; // dark | light | auto | system
  bool dataSaver = true;
  bool videoAutoplayMobileData = true;
  String autoDownload = 'wifi'; // wifi | mobile | never
  bool saveToGallery = false;
  bool notifications = true;
  ThemeMode get themeMode => themeChoice == 'dark' ? ThemeMode.dark
      : themeChoice == 'light' ? ThemeMode.light : ThemeMode.system;
  Future<void> restore() async {
    final p = await SharedPreferences.getInstance();
    themeChoice = p.getString('theme_choice') ?? 'auto';
    dataSaver = p.getBool('data_saver') ?? true;
    videoAutoplayMobileData = p.getBool('video_autoplay_mobile') ?? true;
    autoDownload = p.getString('auto_download') ?? 'wifi';
    saveToGallery = p.getBool('save_to_gallery') ?? false;
    notifications = p.getBool('notifications') ?? true;
    notifyListeners();
  }
  Future<void> cycleTheme() async {
    themeChoice = themeChoice=='light' ? 'dark'
      : themeChoice=='dark' ? 'system' : 'light';
    await save();
  }
  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('theme_choice', themeChoice);
    await p.setBool('data_saver', dataSaver);
    await p.setBool('video_autoplay_mobile', videoAutoplayMobileData);
    await p.setString('auto_download', autoDownload);
    await p.setBool('save_to_gallery', saveToGallery);
    await p.setBool('notifications', notifications);
    notifyListeners();
  }
}
class MsLogo extends StatelessWidget {
  final bool compact;
  const MsLogo({super.key, this.compact=false});
  @override Widget build(BuildContext c) => Row(mainAxisSize: MainAxisSize.min, children:[
    ClipRRect(borderRadius:BorderRadius.circular(9),
      child: Image.asset('assets/icon/icon-512.png',width:34,height:34,fit:BoxFit.cover)),
    if (!compact) ...[const SizedBox(width:8),
      const Text('MiddleSchools',style:TextStyle(fontWeight:FontWeight.w800,fontSize:19)),
      Container(width:7,height:7,margin:const EdgeInsets.only(left:3,top:8),
        decoration:const BoxDecoration(color:MsColors.yellow,shape:BoxShape.circle))],
  ]);
}
class AccentArcs extends StatelessWidget {
  const AccentArcs({super.key});
  @override Widget build(BuildContext c) => Row(children:[
    for (final col in [MsColors.red,MsColors.yellow,MsColors.green])
      Expanded(child: Container(height:4,color:col))]);
}
