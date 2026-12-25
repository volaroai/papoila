import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../pairing/pairing_code.dart';
import '../ui/buttons.dart';
import 'strings.dart';
import 'widgets.dart';

/// For a phone whose camera can't read the code. Pops with the address and the
/// code, exactly as typed.
class TypeScreen extends StatefulWidget {
  const TypeScreen({super.key});

  @override
  State<TypeScreen> createState() => _TypeScreenState();
}

class _TypeScreenState extends State<TypeScreen> {
  final _address = TextEditingController();
  final _code = TextEditingController();
  String? _addressProblem;
  String? _codeProblem;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  void _connect() {
    // Some keyboards for numbers have a comma where the dot should be.
    final address = _address.text.trim().replaceAll(RegExp(r'[,\s]+'), '.');
    final code = _code.text.trim();
    final isAddress =
        InternetAddress.tryParse(address)?.type == InternetAddressType.IPv4;
    setState(() {
      _addressProblem = isAddress ? null : context.strings.setupTypeBadAddress;
      _codeProblem = isPairingCode(code)
          ? null
          : context.strings.setupTypeBadCode;
    });
    if (_addressProblem != null || _codeProblem != null) return;
    Navigator.of(context).pop((address, code));
  }

  @override
  Widget build(BuildContext context) => SetupPage(
    sample: false,
    children: [
      SetupTitle(context.strings.setupTypeTitle),
      TextField(
        controller: _address,
        autofocus: true,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: context.strings.setupTypeAddress,
          errorText: _addressProblem,
          errorMaxLines: 5,
        ),
      ),
      TextField(
        controller: _code,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        onSubmitted: (_) => _connect(),
        decoration: InputDecoration(
          labelText: context.strings.setupTypeCode,
          errorText: _codeProblem,
          errorMaxLines: 5,
        ),
      ),
      const Spacer(),
      AppButton(
        label: context.strings.setupTypeConnect,
        look: ButtonLook.main,
        height: 72,
        onPressed: _connect,
      ),
    ],
  );
}
