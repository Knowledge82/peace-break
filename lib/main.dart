// Entry point. For now: a placeholder that proves the build and the
// configuration work. Real screens arrive in milestone M1 (docs/05-roadmap.md).

import 'package:material_ui/material_ui.dart';

import 'core/env.dart';

void main() {
  runApp(const PeaceBreakApp());
}

class PeaceBreakApp extends StatelessWidget {
  const PeaceBreakApp({super.key});

  @override
  Widget build(BuildContext context) {
    final problems = Env.problems;
    return MaterialApp(
      title: 'Peace Break',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.dark,
      ),
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Not Theme.of(context): this context is ABOVE MaterialApp,
                // so it would not see our theme yet.
                const Text('Peace Break', style: TextStyle(fontSize: 32)),
                const SizedBox(height: 16),
                Text('Backend: ${Env.backend}'),
                const SizedBox(height: 8),
                if (problems.isEmpty)
                  const Text('Config OK')
                else
                  for (final p in problems)
                    Text(p, style: const TextStyle(color: Colors.orange)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
