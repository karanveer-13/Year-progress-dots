import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:async_wallpaper/async_wallpaper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:google_fonts/google_fonts.dart';

// --- BACKGROUND TASK CONFIGURATION ---
const int alarmId = 0;

@pragma('vm:entry-point')
void wallpaperCallback() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Re-initialization might be needed for some plugins in the new isolate
  await WallpaperGenerator.generateAndSetWallpaper();
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AndroidAlarmManager.initialize();

  // Schedule the task if not already running (or just overwrite it to be safe)
  await _scheduleDailyUpdate();

  runApp(const MyApp());
}

Future<void> _scheduleDailyUpdate() async {
  // Calculate delay until next midnight
  final now = DateTime.now();
  // Next midnight:
  final nextMidnight = DateTime(
    now.year,
    now.month,
    now.day + 1,
  ); // 00:00:00 tomorrow

  await AndroidAlarmManager.periodic(
    const Duration(hours: 24),
    alarmId,
    wallpaperCallback,
    startAt: nextMidnight,
    exact: true,
    wakeup: true,
    rescheduleOnReboot: true,
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool isDark = true;

  void toggleTheme(bool value) {
    setState(() {
      isDark = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: isDark ? Brightness.dark : Brightness.light,
        primarySwatch: Colors.red,
        textTheme: GoogleFonts.latoTextTheme(
          isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
        ),
        sliderTheme: SliderThemeData(
          activeTrackColor: Colors.red,
          inactiveTrackColor: isDark ? Colors.grey[800] : Colors.grey[300],
          thumbColor: Colors.white,
          overlayColor: Colors.red.withOpacity(0.2),
        ),
      ),
      home: HomeScreen(isDark: isDark, onThemeChanged: toggleTheme),
    );
  }
}

// --- MAIN UI SCREEN ---
class HomeScreen extends StatefulWidget {
  final bool isDark;
  final Function(bool) onThemeChanged;

  const HomeScreen({
    super.key,
    required this.isDark,
    required this.onThemeChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Color activeColor = const Color(0xFFFF3B30);
  int displayMode = 0; // 0 = percentage, 1 = days left, 2 = both
  bool isGenerating = false;

  // --- LAYOUT STATE VARIABLES (Defaults) ---
  double gridTopPct = 0.25; // 25% down from top
  double gridWidthPct = 0.75; // 75% of screen width
  double textGapPct = 0.05; // Gap between grid and text
  double textSizePct = 0.05; // Font size

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      int colorValue = prefs.getInt('activeColor') ?? 0xFFFF3B30;
      activeColor = Color(colorValue);
      displayMode = prefs.getInt('displayMode') ?? 0;

      // Load Layout Prefs
      gridTopPct = prefs.getDouble('gridTopPct') ?? 0.25;
      gridWidthPct = prefs.getDouble('gridWidthPct') ?? 0.75;
      textGapPct = prefs.getDouble('textGapPct') ?? 0.05;
      textSizePct = prefs.getDouble('textSizePct') ?? 0.05;
    });
  }

  Future<void> _savePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('activeColor', activeColor.value);
    await prefs.setInt('displayMode', displayMode);
    await prefs.setBool('isDarkTheme', widget.isDark);

    // Save Layout Prefs
    await prefs.setDouble('gridTopPct', gridTopPct);
    await prefs.setDouble('gridWidthPct', gridWidthPct);
    await prefs.setDouble('textGapPct', textGapPct);
    await prefs.setDouble('textSizePct', textSizePct);
  }

  Future<void> _updateWallpaper() async {
    setState(() => isGenerating = true);
    await _savePreferences();

    try {
      await WallpaperGenerator.generateAndSetWallpaper();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Wallpaper Updated Successfully!")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    } finally {
      setState(() => isGenerating = false);
    }
  }

  void _pickColor() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pick Accent Color'),
        content: SingleChildScrollView(
          child: BlockPicker(
            pickerColor: activeColor,
            onColorChanged: (color) {
              setState(() => activeColor = color);
            },
          ),
        ),
        actions: [
          TextButton(
            child: const Text('Done'),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Year Progress"),
        actions: [
          IconButton(
            icon: Icon(widget.isDark ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => widget.onThemeChanged(!widget.isDark),
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Wallpaper Preview Area
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 9 / 19,
                child: Container(
                  margin: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(blurRadius: 10, color: Colors.black26),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(19),
                    child: CustomPaint(
                      painter: PreviewPainter(
                        activeColor: activeColor,
                        isDark: widget.isDark,
                        displayMode: displayMode,
                        // Pass dynamic values to preview
                        gridTopPct: gridTopPct,
                        gridWidthPct: gridWidthPct,
                        textGapPct: textGapPct,
                        textSizePct: textSizePct,
                      ),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 2. Controls Area (Scrollable now)
          Container(
            height: 300, // Fixed height for controls
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            decoration: BoxDecoration(
              color: widget.isDark ? Colors.grey[900] : Colors.grey[200],
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(25),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Main Controls
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Mode",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      ToggleButtons(
                        constraints: const BoxConstraints(
                          minHeight: 30,
                          minWidth: 60,
                        ),
                        isSelected: [
                          displayMode == 0,
                          displayMode == 1,
                          displayMode == 2,
                        ],
                        onPressed: (index) =>
                            setState(() => displayMode = index),
                        borderRadius: BorderRadius.circular(8),
                        children: const [
                          Text("%", style: TextStyle(fontSize: 12)),
                          Text("days", style: TextStyle(fontSize: 12)),
                          Text("both", style: TextStyle(fontSize: 12)),
                        ],
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: _pickColor,
                        child: CircleAvatar(
                          backgroundColor: activeColor,
                          radius: 15,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 30),

                  // SLIDERS
                  _buildSlider(
                    "Grid Position Y",
                    gridTopPct,
                    0.0,
                    0.6,
                    (v) => setState(() => gridTopPct = v),
                  ),
                  _buildSlider(
                    "Grid Size / Width",
                    gridWidthPct,
                    0.3,
                    0.95,
                    (v) => setState(() => gridWidthPct = v),
                  ),
                  _buildSlider(
                    "Text Position Y",
                    textGapPct,
                    0.0,
                    0.3,
                    (v) => setState(() => textGapPct = v),
                  ),
                  _buildSlider(
                    "Text Size",
                    textSizePct,
                    0.002,
                    0.07,
                    (v) => setState(() => textSizePct = v),
                  ),

                  const SizedBox(height: 20),

                  // Action Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: activeColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: isGenerating ? null : _updateWallpaper,
                      child: isGenerating
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text("SET WALLPAPER"),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: TextButton(
                      onPressed: () async {
                        var status =
                            await Permission.ignoreBatteryOptimizations.status;
                        if (!status.isGranted) {
                          await Permission.ignoreBatteryOptimizations.request();
                        }
                        if (mounted) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) => const WallpaperHelpScreen(),
                            ),
                          );
                        }
                      },
                      child: const Text(
                        "Wallpaper Update Help",
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlider(
    String label,
    double value,
    double min,
    double max,
    Function(double) onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 5, bottom: 2),
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        SizedBox(
          height: 30,
          child: Slider(value: value, min: min, max: max, onChanged: onChanged),
        ),
      ],
    );
  }
}

// --- HELP SCREEN ---
class WallpaperHelpScreen extends StatelessWidget {
  const WallpaperHelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Wallpaper Update Help")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Ensure Daily Wallpaper Updates Work",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text(
              "To update your wallpaper automatically at midnight, the app needs to keep running in the background.\n\n"
              "We have requested the system to ignore battery optimizations for this app.\n\n"
              "Depending on your device, you may also need to:\n"
              "• Allow background activity\n"
              "• Allow auto-start\n"
              "• Disable battery restrictions\n"
              "• Allow running in sleep or doze mode\n\n"
              "Most phones restrict background tasks by default to save battery.\n"
              "If you notice the wallpaper stops updating, check battery settings for this app.",
              style: TextStyle(fontSize: 16, height: 1.4),
            ),
            const SizedBox(height: 20),
            const Text(
              "Optional OEM-specific notes:",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            const Text(
              "• Xiaomi, Redmi, and POCO devices: Enable Auto-start and set battery mode to 'No restrictions' in Battery settings.\n"
              "• OnePlus, Oppo, and Realme devices: Turn off battery optimization or set battery mode to 'Unrestricted'.\n"
              "• Samsung devices: Allow background activity and disable 'Put app to sleep' in Battery settings.\n"
              "• Pixel and Nothing devices: Battery optimization exception is usually enough, though stock Android may still pause background tasks.\n",
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 30),
            Center(
              child: Column(
                children: [
                  ElevatedButton(
                    onPressed: () async {
                      await openAppSettings();
                    },
                    child: const Text("Open App Settings"),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text("Done"),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- GENERATION LOGIC ---

class WallpaperGenerator {
  static Future<void> generateAndSetWallpaper() async {
    final prefs = await SharedPreferences.getInstance();
    final int colorVal = prefs.getInt('activeColor') ?? 0xFFFF3B30;
    final int displayMode = prefs.getInt('displayMode') ?? 0;
    final bool isDark = prefs.getBool('isDarkTheme') ?? true;

    // Load Saved Layout Config
    final double gridTopPct = prefs.getDouble('gridTopPct') ?? 0.25;
    final double gridWidthPct = prefs.getDouble('gridWidthPct') ?? 0.75;
    final double textGapPct = prefs.getDouble('textGapPct') ?? 0.05;
    final double textSizePct = prefs.getDouble('textSizePct') ?? 0.05;

    final Color activeColor = Color(colorVal);

    const double width = 1080;
    const double height = 2400;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromPoints(Offset.zero, const Offset(width, height)),
    );

    _drawCanvasContent(
      canvas,
      const Size(width, height),
      activeColor,
      isDark,
      displayMode,
      gridTopPct,
      gridWidthPct,
      textGapPct,
      textSizePct,
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final buffer = byteData!.buffer.asUint8List();

    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/daily_wallpaper.png';
    final file = File(filePath);
    await file.writeAsBytes(buffer);

    try {
      await AsyncWallpaper.setWallpaperFromFile(
        filePath: filePath,
        wallpaperLocation: AsyncWallpaper.LOCK_SCREEN,
      );
    } catch (e) {
      // Handle error
      rethrow;
    }
  }

  static void _drawCanvasContent(
    Canvas canvas,
    Size size,
    Color activeColor,
    bool isDark,
    int displayMode,
    double gridTopPct,
    double gridWidthPct,
    double textGapPct,
    double textSizePct,
  ) {
    final DateTime now = DateTime.now();
    final int year = now.year;
    final int totalDays =
        (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)) ? 366 : 365;
    final int dayOfYear = int.parse(DateFormat("D").format(now));

    // Background
    final Paint bgPaint = Paint()
      ..color = isDark ? const Color(0xFF121212) : const Color(0xFFFAFAFA);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    // --- GRID CALCULATION ---
    final double gridWidth = size.width * gridWidthPct;
    const int columns = 14;
    final double dotSize = gridWidth / columns * 0.5;
    final double spacing = gridWidth / columns;
    final int rows = (totalDays / columns).ceil();

    final double startX = (size.width - gridWidth) / 2 + (spacing / 2);
    final double startY = size.height * gridTopPct;

    final Paint dotPaint = Paint();

    for (int i = 0; i < totalDays; i++) {
      int col = i % columns;
      int row = i ~/ columns;

      double x = startX + (col * spacing);
      double y = startY + (row * spacing);

      if (i < dayOfYear - 1) {
        // Changed from: i < dayOfYear
        dotPaint.color = isDark
            ? const Color(0xFF333333)
            : const Color(0xFFE0E0E0);
      } else if (i == dayOfYear - 1) {
        // Changed from: i == dayOfYear
        dotPaint.color = activeColor;
      } else {
        dotPaint.color = isDark
            ? const Color(0xFF222222)
            : const Color(0xFFF5F5F5);
      }

      canvas.drawCircle(Offset(x, y), dotSize / 2, dotPaint);
    }

    // --- TEXT CALCULATION ---
    final double gridHeight = rows * spacing;
    final double textY = startY + gridHeight + (size.height * textGapPct);
    final double centerX = size.width / 2;

    final int daysLeft = totalDays - dayOfYear;
    final int percent = ((dayOfYear / totalDays) * 100).floor();

    if (displayMode == 0) {
      // Percentage only (light grey)
      String statusText = "$percent% complete";
      final statusStyle = TextStyle(
        color: isDark ? Colors.grey[400] : Colors.grey[700],
        fontSize: size.width * textSizePct,
        fontWeight: FontWeight.w400,
        letterSpacing: 2.0,
        fontFamily: 'Roboto',
      );
      _drawText(canvas, statusText, centerX, textY, statusStyle);
    } else if (displayMode == 1) {
      // Days left only (user color)
      String statusText = "$daysLeft days left";
      final statusStyle = TextStyle(
        color: activeColor,
        fontSize: size.width * textSizePct,
        fontWeight: FontWeight.w400,
        letterSpacing: 2.0,
        fontFamily: 'Roboto',
      );
      _drawText(canvas, statusText, centerX, textY, statusStyle);
    } else {
      // Both: "x days left ∙ y% complete"
      _drawCombinedText(
        canvas,
        daysLeft,
        percent,
        centerX,
        textY,
        size.width * textSizePct,
        activeColor,
        isDark,
      );
    }
  }

  static void _drawCombinedText(
    ui.Canvas canvas,
    int daysLeft,
    int percent,
    double centerX,
    double y,
    double fontSize,
    Color activeColor,
    bool isDark,
  ) {
    final daysStyle = TextStyle(
      color: activeColor,
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      letterSpacing: 2.0,
      fontFamily: 'Roboto',
    );

    final separatorStyle = TextStyle(
      color: isDark ? Colors.grey[400] : Colors.grey[700],
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      letterSpacing: 2.0,
      fontFamily: 'Roboto',
    );

    final percentStyle = TextStyle(
      color: isDark ? Colors.grey[400] : Colors.grey[700],
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      letterSpacing: 2.0,
      fontFamily: 'Roboto',
    );

    final textSpan = TextSpan(
      children: [
        TextSpan(text: "$daysLeft days left ", style: daysStyle),
        TextSpan(text: "∙ ", style: separatorStyle),
        TextSpan(text: "$percent% complete", style: percentStyle),
      ],
    );

    final textPainter = TextPainter(
      text: textSpan,
      textDirection: ui.TextDirection.ltr,
      textAlign: TextAlign.center,
    );

    textPainter.layout();
    textPainter.paint(canvas, Offset(centerX - (textPainter.width / 2), y));
  }

  static void _drawText(
    ui.Canvas canvas,
    String text,
    double x,
    double y,
    TextStyle style,
  ) {
    final textSpan = TextSpan(text: text, style: style);
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: ui.TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    textPainter.layout();
    textPainter.paint(canvas, Offset(x - (textPainter.width / 2), y));
  }
}

// --- PREVIEW PAINTER ---
class PreviewPainter extends CustomPainter {
  final Color activeColor;
  final bool isDark;
  final int displayMode;
  final double gridTopPct;
  final double gridWidthPct;
  final double textGapPct;
  final double textSizePct;

  PreviewPainter({
    required this.activeColor,
    required this.isDark,
    required this.displayMode,
    required this.gridTopPct,
    required this.gridWidthPct,
    required this.textGapPct,
    required this.textSizePct,
  });

  @override
  void paint(Canvas canvas, Size size) {
    WallpaperGenerator._drawCanvasContent(
      canvas,
      size,
      activeColor,
      isDark,
      displayMode,
      gridTopPct,
      gridWidthPct,
      textGapPct,
      textSizePct,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
