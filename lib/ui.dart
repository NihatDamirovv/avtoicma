import 'package:flutter/material.dart';

const paper = Color(0xfff7f8f2);
const forest = Color(0xff1b3026);
const ink = Color(0xff17251f);
const muted = Color(0xff55665c);
const lime = Color(0xffd8f57c);
const pale = Color(0xffe9efe5);
const stroke = Color(0xffe0e6dc);
const burnt = Color(0xff974722);
const peach = Color(0xfffaede2);
const car = 'assets/elantra.png';

class Avatar extends StatelessWidget {
  const Avatar(
    this.initials, {
    this.photo = false,
    this.size = 40,
    this.strong = false,
    super.key,
  });
  final String initials;
  final bool photo, strong;
  final double size;
  @override
  Widget build(BuildContext context) => ClipOval(
    child: SizedBox.square(
      dimension: size,
      child: photo
          ? Image.asset(car, fit: BoxFit.cover)
          : ColoredBox(
              color: strong ? forest : pale,
              child: Center(
                child: Text(
                  initials,
                  style: TextStyle(
                    color: strong ? lime : forest,
                    fontWeight: FontWeight.w700,
                    fontSize: size * .31,
                  ),
                ),
              ),
            ),
    ),
  );
}

class SmallLabel extends StatelessWidget {
  const SmallLabel(
    this.text, {
    this.color = forest,
    this.background = pale,
    this.icon,
    super.key,
  });
  final String text;
  final Color color, background;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {this.action, super.key});
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 29,
            height: 1.1,
            letterSpacing: -1.4,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      ?action,
    ],
  );
}

class AppButton extends StatelessWidget {
  const AppButton(
    this.text, {
    required this.onTap,
    this.icon,
    this.dark = false,
    super.key,
  });
  final String text;
  final VoidCallback onTap;
  final IconData? icon;
  final bool dark;
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: dark ? forest : lime,
      foregroundColor: dark ? Colors.white : forest,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        fontFamily: 'Poppins',
        fontWeight: FontWeight.w700,
        fontSize: 11,
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 16), const SizedBox(width: 5)],
        Text(text),
      ],
    ),
  );
}

class InputBox extends StatelessWidget {
  const InputBox(
    this.hint, {
    this.icon = Icons.search,
    this.controller,
    this.onSubmitted,
    super.key,
  });
  final String hint;
  final IconData icon;
  final TextEditingController? controller;
  final ValueChanged<String>? onSubmitted;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onSubmitted: onSubmitted,
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    decoration: InputDecoration(
      filled: true,
      fillColor: Colors.white,
      prefixIcon: Icon(icon, color: muted, size: 20),
      hintText: hint,
      hintStyle: const TextStyle(color: muted, fontSize: 12),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: stroke),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: forest),
      ),
    ),
  );
}

class Filters extends StatelessWidget {
  const Filters(this.options, {this.selected = 0, this.onSelect, super.key});
  final List<String> options;
  final int selected;
  final ValueChanged<int>? onSelect;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (var i = 0; i < options.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 7),
            child: InkWell(
              onTap: onSelect == null ? null : () => onSelect!(i),
              borderRadius: BorderRadius.circular(9),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: selected == i ? forest : Colors.white,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: selected == i ? forest : stroke),
                ),
                child: Text(
                  options[i],
                  style: TextStyle(
                    color: selected == i ? Colors.white : muted,
                    fontSize: 11,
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

BoxDecoration cardStyle({Color color = Colors.white, double radius = 17}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: stroke),
    );
