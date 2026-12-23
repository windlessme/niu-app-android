import 'dart:async';
import 'package:flutter/material.dart';
import '../../shared/shared.dart';
import 'event_actions.dart';
import 'event_models.dart';

/// Native form for the school's RegData page (contact, meal, certificate).
class EventRegistrationEditScreen extends StatefulWidget {
  const EventRegistrationEditScreen({
    super.key,
    required this.event,
    required this.actions,
    this.onOpenWeb,
  });
  final CampusEvent event;
  final EventActions actions;
  final VoidCallback? onOpenWeb;
  @override
  State<EventRegistrationEditScreen> createState() =>
      _EventRegistrationEditScreenState();
}

class _EventRegistrationEditScreenState
    extends State<EventRegistrationEditScreen> {
  late Future<EventRegistrationForm> future = widget.actions.loadForm(
    widget.event,
  );
  final tel = TextEditingController();
  final email = TextEditingController();
  final memo = TextEditingController();
  String? food, proof;
  bool filled = false, saving = false;
  EventActionResult? failure;

  @override
  void dispose() {
    tel.dispose();
    email.dispose();
    memo.dispose();
    super.dispose();
  }

  void fill(EventRegistrationForm form) {
    if (filled) return;
    filled = true;
    tel.text = form.tel;
    email.text = form.email;
    memo.text = form.memo;
    food = form.food.where((c) => c.checked).firstOrNull?.value;
    proof = form.proof.where((c) => c.checked).firstOrNull?.value;
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      failure = null;
    });
    final result = await widget.actions.save(
      widget.event,
      tel: tel.text.trim(),
      email: email.text.trim(),
      memo: memo.text.trim(),
      food: food,
      proof: proof,
    );
    if (!mounted) return;
    if (result.success) {
      Navigator.of(context).pop(result);
      return;
    }
    setState(() {
      saving = false;
      failure = result;
    });
  }

  Widget choices(
    String title,
    List<EventChoice> options,
    String? value,
    ValueChanged<String> onChanged,
  ) => NiuSection(
    title: title,
    child: NiuGroup(
      insetDividers: NiuSpacing.lg,
      children: [
        for (final option in options)
          Semantics(
            selected: option.value == value,
            inMutuallyExclusiveGroup: true,
            child: NiuRow(
              title: option.label,
              chevron: false,
              onTap: saving
                  ? null
                  : () => setState(() => onChanged(option.value)),
              trailing: Icon(
                option.value == value
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: option.value == value
                    ? NiuColors.of(context).accent
                    : NiuColors.of(context).inkTertiary,
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<EventRegistrationForm>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        final message = snapshot.error is EventFormUnavailable
            ? (snapshot.error as EventFormUnavailable).message
            : '無法讀取報名資料，請稍後再試。';
        return NiuScrollPage(
          title: '修改報名資料',
          children: [
            NiuError(
              title: '無法讀取報名資料',
              message: message,
              onRetry: () => setState(
                () => future = widget.actions.loadForm(widget.event),
              ),
              secondaryAction: widget.onOpenWeb == null
                  ? null
                  : TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onOpenWeb!();
                      },
                      child: const Text('在學校網頁操作'),
                    ),
            ),
          ],
        );
      }
      if (!snapshot.hasData) {
        return const NiuScrollPage(
          title: '修改報名資料',
          children: [NiuLoading(message: '正在讀取報名資料')],
        );
      }
      final form = snapshot.data!;
      fill(form);
      return NiuScrollPage(
        title: '修改報名資料',
        bottomBar: FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? '正在儲存' : '儲存修改'),
        ),
        children: [
          Text(
            widget.event.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (failure != null) ...[
            const SizedBox(height: NiuSpacing.lg),
            NiuBanner(tone: NiuTone.warning, message: failure!.message),
          ],
          if (form.info.isNotEmpty)
            NiuSection(
              title: '基本資料',
              child: NiuCard(
                child: Column(
                  children: [
                    for (final (label, value) in form.info)
                      NiuKeyValue(label: label, value: value),
                  ],
                ),
              ),
            ),
          NiuSection(
            title: '聯絡資訊',
            child: NiuCard(
              child: Column(
                children: [
                  TextField(
                    controller: tel,
                    enabled: !saving,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: '電話'),
                  ),
                  const SizedBox(height: NiuSpacing.md),
                  TextField(
                    controller: email,
                    enabled: !saving,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: '信箱'),
                  ),
                ],
              ),
            ),
          ),
          if (form.food.isNotEmpty)
            choices('飲食', form.food, food, (v) => food = v),
          if (form.proof.isNotEmpty)
            choices('活動認證', form.proof, proof, (v) => proof = v),
          NiuSection(
            title: '備註',
            child: NiuCard(
              child: TextField(
                controller: memo,
                enabled: !saving,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(hintText: '選填'),
              ),
            ),
          ),
        ],
      );
    },
  );
}
