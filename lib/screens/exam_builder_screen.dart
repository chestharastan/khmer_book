import 'dart:ui';

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ── Palette ────────────────────────────────────────────────────────────────────

const _bg = Color(0xFFF5F5F7);
const _ink = Color(0xFF18181B);
const _muted = Color(0xFF71717A);
const _line = Color(0x4D3F3F46);
const _glass = Color(0xCCFFFFFF);

const _pastels = [
  Color(0xFFE5E5EA),
  Color(0xFFEEEEF0),
  Color(0xFFDADAE0),
  Color(0xFFF2F2F4),
  Color(0xFFE9E9ED),
];

// ── Data models ────────────────────────────────────────────────────────────────

class _Pill {
  final Color color;
  final int flex;
  final TextEditingController ctrl = TextEditingController();
  _Pill({required this.color, required this.flex});
}

List<_Pill> _makePills(Random rng, int n) => List.generate(
  n,
  (_) => _Pill(
    color: _pastels[rng.nextInt(_pastels.length)],
    flex: rng.nextInt(6) + 1,
  ),
);

class _McqCard {
  final List<List<_Pill>> pillRows; // 2 rows × 3 pills
  final List<TextEditingController> choiceCtrls;
  final List<bool> checked;
  _McqCard(Random rng)
    : pillRows = [_makePills(rng, 3), _makePills(rng, 3)],
      choiceCtrls = List.generate(3, (_) => TextEditingController()),
      checked = [false, false, false];
}

class _FillCard {
  final List<List<_Pill>> pillRows; // 2 rows × 2 pills
  final TextEditingController answerCtrl = TextEditingController();
  _FillCard(Random rng) : pillRows = [_makePills(rng, 2), _makePills(rng, 2)];
}

class _SaCard {
  final List<_Pill> pills; // 1 row × 2 pills
  final TextEditingController textCtrl = TextEditingController();
  _SaCard(Random rng) : pills = _makePills(rng, 2);
}

// ── Screen ─────────────────────────────────────────────────────────────────────

class ExamBuilderScreen extends StatefulWidget {
  const ExamBuilderScreen({super.key});

  @override
  State<ExamBuilderScreen> createState() => _ExamBuilderScreenState();
}

class _ExamBuilderScreenState extends State<ExamBuilderScreen> {
  final _rng = Random();
  int _navIndex = 2; // AI tab active by default

  final List<_McqCard> _mcq = [];
  final List<_FillCard> _fill = [];
  final List<_SaCard> _sa = [];

  @override
  void initState() {
    super.initState();
    _mcq.add(_McqCard(_rng));
    _fill.add(_FillCard(_rng));
    _sa.add(_SaCard(_rng));
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.battambang(fontSize: 13)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.black.withValues(alpha: 0.85),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(milliseconds: 1600),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: _buildAppBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildBannerCard(),
            _buildSection(
              numeral: 'I',
              title: 'ជ្រើសរើស',
              subtitle: 'Multiple Choice',
              cards: [
                for (int i = 0; i < _mcq.length; i++)
                  _McqCardWidget(
                    key: ValueKey('mcq-$i'),
                    index: i,
                    card: _mcq[i],
                    onDelete: () {
                      setState(() => _mcq.removeAt(i));
                      _toast('Question ${i + 1} removed');
                    },
                    onChecked: (ci, v) =>
                        setState(() => _mcq[i].checked[ci] = v),
                  ),
              ],
              onAdd: () {
                setState(() => _mcq.add(_McqCard(_rng)));
                _toast('Question ${_mcq.length} added');
              },
            ),
            _buildSection(
              numeral: 'II',
              title: 'បំពេញចន្លោះ',
              subtitle: 'Fill in Blank',
              cards: [
                for (int i = 0; i < _fill.length; i++)
                  _FillCardWidget(
                    key: ValueKey('fill-$i'),
                    index: i,
                    card: _fill[i],
                    onDelete: () {
                      setState(() => _fill.removeAt(i));
                      _toast('Question ${i + 1} removed');
                    },
                  ),
              ],
              onAdd: () {
                setState(() => _fill.add(_FillCard(_rng)));
                _toast('Question ${_fill.length} added');
              },
            ),
            _buildSection(
              numeral: 'III',
              title: 'ឆ្លើយសំណួរ',
              subtitle: 'Answer Question',
              cards: [
                for (int i = 0; i < _sa.length; i++)
                  _SaCardWidget(
                    key: ValueKey('sa-$i'),
                    index: i,
                    card: _sa[i],
                    onDelete: () {
                      setState(() => _sa.removeAt(i));
                      _toast('Question ${i + 1} removed');
                    },
                  ),
              ],
              onAdd: () {
                setState(() => _sa.add(_SaCard(_rng)));
                _toast('Question ${_sa.length} added');
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  // ── App bar ───────────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar() => AppBar(
    backgroundColor: Colors.transparent,
    foregroundColor: _ink,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    flexibleSpace: const _FrostedSurface(),
    titleSpacing: 16,
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: _ink,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.auto_awesome, size: 17, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Text(
          'AI Assistant',
          style: GoogleFonts.battambang(
            color: _ink,
            fontSize: 16,
            fontWeight: FontWeight.normal,
            letterSpacing: -0.1,
          ),
        ),
      ],
    ),
    actions: [
      Container(
        margin: const EdgeInsets.only(right: 16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.72),
          border: Border.all(color: _line, width: 0.5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          'EXAM BUILDER',
          style: GoogleFonts.battambang(
            color: _muted,
            fontSize: 10,
            fontWeight: FontWeight.normal,
          ),
        ),
      ),
    ],
  );

  // ── Banner card ───────────────────────────────────────────────────────────────

  Widget _buildBannerCard() => _GlassPanel(
    margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ប្រឡងឆមាស ២០២៥',
          style: GoogleFonts.battambang(
            color: _ink,
            fontSize: 17,
            fontWeight: FontWeight.normal,
            letterSpacing: -0.1,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _BannerChip(label: 'Physics'),
            _BannerChip(label: 'Grade 10'),
            _BannerChip(label: '60 min'),
            _BannerChip(
              label: '${_mcq.length + _fill.length + _sa.length} Questions',
            ),
          ],
        ),
      ],
    ),
  );

  // ── Section wrapper ────────────────────────────────────────────────────────────

  Widget _buildSection({
    required String numeral,
    required String title,
    required String subtitle,
    required List<Widget> cards,
    required VoidCallback onAdd,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section header
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.black87, width: 1.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  numeral,
                  style: GoogleFonts.battambang(
                    fontSize: 10,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.battambang(
                      fontSize: 15,
                      fontWeight: FontWeight.normal,
                      height: 1.2,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.battambang(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(color: Color(0xFFE5E5EA), height: 1),
          const SizedBox(height: 12),
          // Cards
          ...cards,
          const SizedBox(height: 8),
          // Add button
          _AddButton(onPressed: onAdd),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  // ── Bottom nav ────────────────────────────────────────────────────────────────

  Widget _buildBottomNav() => ClipRect(
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.78),
          border: const Border(top: BorderSide(color: _line, width: 0.5)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _NavItem(
              icon: Icons.menu_book_outlined,
              active: _navIndex == 0,
              onTap: () => setState(() => _navIndex = 0),
            ),
            _NavItem(
              icon: Icons.help_outline_rounded,
              active: _navIndex == 1,
              onTap: () => setState(() => _navIndex = 1),
            ),
            _NavItem(
              icon: Icons.auto_awesome,
              active: _navIndex == 2,
              onTap: () => setState(() => _navIndex = 2),
              isAi: true,
            ),
          ],
        ),
      ),
    ),
  );
}

// ── Nav item ───────────────────────────────────────────────────────────────────

class _NavItem extends StatelessWidget {
  final IconData icon;
  final bool active;
  final bool isAi;
  final VoidCallback onTap;
  const _NavItem({
    required this.icon,
    required this.active,
    required this.onTap,
    this.isAi = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        child: isAi && active
            ? Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _ink,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  size: 18,
                  color: Colors.white,
                ),
              )
            : Icon(icon, size: 24, color: active ? _ink : Colors.grey.shade400),
      ),
    );
  }
}

// ── Banner chip ────────────────────────────────────────────────────────────────

class _BannerChip extends StatelessWidget {
  final String label;
  const _BannerChip({required this.label});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _line, width: 0.5),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: _muted,
        fontSize: 11,
        fontWeight: FontWeight.normal,
      ),
    ),
  );
}

// ── Add button ─────────────────────────────────────────────────────────────────

class _AddButton extends StatefulWidget {
  final VoidCallback onPressed;
  const _AddButton({required this.onPressed});

  @override
  State<_AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<_AddButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 46,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.58),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _hovered ? _ink : _line,
              width: _hovered ? 1 : 0.5,
            ),
          ),
          child: Center(
            child: Text(
              'Add Question',
              style: GoogleFonts.battambang(
                fontSize: 13,
                color: _hovered ? _ink : _muted,
                fontWeight: FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Pill widget ────────────────────────────────────────────────────────────────

class _PillInput extends StatelessWidget {
  final _Pill pill;
  const _PillInput({required this.pill});

  @override
  Widget build(BuildContext context) => Container(
    height: 22,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: pill.color,
      borderRadius: BorderRadius.circular(11),
    ),
    alignment: Alignment.center,
    child: TextField(
      controller: pill.ctrl,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 11, height: 1, color: Colors.black87),
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.zero,
        border: InputBorder.none,
      ),
    ),
  );
}

Widget _pillRow(List<_Pill> pills) => Row(
  children: [
    for (int i = 0; i < pills.length; i++) ...[
      Flexible(
        flex: pills[i].flex,
        child: _PillInput(pill: pills[i]),
      ),
      if (i < pills.length - 1) const SizedBox(width: 6),
    ],
  ],
);

// ── Card base ─────────────────────────────────────────────────────────────────

Widget _cardShell({
  required int index,
  required VoidCallback onDelete,
  required List<Widget> children,
}) {
  return TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOut,
    builder: (ctx, v, child) => Transform.translate(
      offset: Offset(0, 18 * (1 - v)),
      child: Opacity(opacity: v, child: child),
    ),
    child: _GlassPanel(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Title row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'សំណួរ ${index + 1}',
                style: GoogleFonts.battambang(
                  fontSize: 13,
                  fontWeight: FontWeight.normal,
                ),
              ),
              GestureDetector(
                onTap: onDelete,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.74),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _line, width: 0.5),
                  ),
                  child: const Icon(
                    Icons.close,
                    size: 14,
                    color: Colors.black54,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

// ── MCQ card ───────────────────────────────────────────────────────────────────

class _McqCardWidget extends StatefulWidget {
  final int index;
  final _McqCard card;
  final VoidCallback onDelete;
  final void Function(int, bool) onChecked;
  const _McqCardWidget({
    super.key,
    required this.index,
    required this.card,
    required this.onDelete,
    required this.onChecked,
  });

  @override
  State<_McqCardWidget> createState() => _McqCardWidgetState();
}

class _McqCardWidgetState extends State<_McqCardWidget> {
  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    return _cardShell(
      index: widget.index,
      onDelete: widget.onDelete,
      children: [
        _pillRow(card.pillRows[0]),
        const SizedBox(height: 6),
        _pillRow(card.pillRows[1]),
        const SizedBox(height: 10),
        // Choice row: 3 items
        Row(
          children: [
            for (int i = 0; i < 3; i++) ...[
              Expanded(
                child: _ChoiceItem(
                  ctrl: card.choiceCtrls[i],
                  checked: card.checked[i],
                  onToggle: () =>
                      setState(() => card.checked[i] = !card.checked[i]),
                ),
              ),
              if (i < 2) const SizedBox(width: 6),
            ],
          ],
        ),
      ],
    );
  }
}

class _ChoiceItem extends StatelessWidget {
  final TextEditingController ctrl;
  final bool checked;
  final VoidCallback onToggle;
  const _ChoiceItem({
    required this.ctrl,
    required this.checked,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      GestureDetector(
        onTap: onToggle,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: checked ? _ink : Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: checked ? _ink : Colors.grey.shade300,
              width: 1.5,
            ),
          ),
          child: checked
              ? const Icon(Icons.check, size: 15, color: Colors.white)
              : null,
        ),
      ),
      const SizedBox(width: 4),
      Expanded(
        child: Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(11),
          ),
          alignment: Alignment.center,
          child: TextField(
            controller: ctrl,
            style: const TextStyle(
              fontSize: 11,
              height: 1,
              color: Colors.black87,
            ),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
            ),
          ),
        ),
      ),
    ],
  );
}

// ── Fill card ──────────────────────────────────────────────────────────────────

class _FillCardWidget extends StatelessWidget {
  final int index;
  final _FillCard card;
  final VoidCallback onDelete;
  const _FillCardWidget({
    super.key,
    required this.index,
    required this.card,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return _cardShell(
      index: index,
      onDelete: onDelete,
      children: [
        _pillRow(card.pillRows[0]),
        const SizedBox(height: 6),
        _pillRow(card.pillRows[1]),
        const SizedBox(height: 10),
        TextField(
          controller: card.answerCtrl,
          style: GoogleFonts.battambang(fontSize: 13, color: Colors.black87),
          decoration: InputDecoration(
            labelText: 'ចម្លើយ',
            labelStyle: GoogleFonts.battambang(
              fontSize: 12,
              color: Colors.grey.shade500,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Colors.black, width: 1.5),
            ),
            filled: true,
            fillColor: Colors.grey.shade50,
          ),
        ),
      ],
    );
  }
}

// ── Short answer card ──────────────────────────────────────────────────────────

class _SaCardWidget extends StatelessWidget {
  final int index;
  final _SaCard card;
  final VoidCallback onDelete;
  const _SaCardWidget({
    super.key,
    required this.index,
    required this.card,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return _cardShell(
      index: index,
      onDelete: onDelete,
      children: [
        _pillRow(card.pills),
        const SizedBox(height: 10),
        TextField(
          controller: card.textCtrl,
          maxLines: 4,
          style: GoogleFonts.battambang(fontSize: 13, color: Colors.black87),
          decoration: InputDecoration(
            labelText: 'ចម្លើយ',
            alignLabelWithHint: true,
            labelStyle: GoogleFonts.battambang(
              fontSize: 12,
              color: Colors.grey.shade500,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Colors.black, width: 1.5),
            ),
            filled: true,
            fillColor: Colors.grey.shade50,
          ),
        ),
      ],
    );
  }
}

class _FrostedSurface extends StatelessWidget {
  const _FrostedSurface();

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.72),
            border: const Border(bottom: BorderSide(color: _line, width: 0.5)),
          ),
        ),
      ),
    );
  }
}

class _GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;

  const _GlassPanel({required this.child, this.margin, this.padding});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: _glass,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _line, width: 0.5),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
