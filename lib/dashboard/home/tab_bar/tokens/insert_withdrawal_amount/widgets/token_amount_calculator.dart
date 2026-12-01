import 'dart:async';

import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/l10n/l10n.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

typedef SelectedTokenChangedCallback = TokenModel Function();

class TokenAmountCalculatorView extends StatelessWidget {
  const TokenAmountCalculatorView({super.key, required this.selectedToken});

  final TokenModel selectedToken;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<TokenAmountCalculatorCubit>(
      create: (_) => TokenAmountCalculatorCubit(
        insertWithdrawalPageCubit: context.read<InsertWithdrawalPageCubit>(),
      ),
      child: TokenAmountCalculatorPage(selectedToken: selectedToken),
    );
  }
}

class TokenAmountCalculatorPage extends StatefulWidget {
  const TokenAmountCalculatorPage({super.key, required this.selectedToken});

  final TokenModel selectedToken;

  @override
  State<TokenAmountCalculatorPage> createState() =>
      _TokenAmountCalculatorPageState();
}

class _TokenAmountCalculatorPageState extends State<TokenAmountCalculatorPage> {
  final amountController = TextEditingController();

  @override
  void initState() {
    super.initState();
  }

  Future<void> _onPaste() async {
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text ?? '';

    final isValidAmount = Decimal.tryParse(text);
    if (isValidAmount == null) {
      return;
    }

    if (text.isEmpty) {
      return;
    } else {
      context.read<TokenAmountCalculatorCubit>().setAmount(
        amount: text,
        selectedToken: widget.selectedToken,
      );
    }
  }

  /// The platform text field menu, whose Paste sets the clipboard amount
  /// through [_onPaste] instead of inserting it through the digits-only
  /// formatter.
  Widget _contextMenu(BuildContext context, EditableTextState state) {
    final buttonItems = [
      for (final item in state.contextMenuButtonItems)
        if (item.type == ContextMenuButtonType.paste)
          item.copyWith(
            onPressed: () {
              state.hideToolbar();
              unawaited(_onPaste());
            },
          )
        else
          item,
    ];
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: buttonItems,
    );
  }

  @override
  void dispose() {
    amountController.dispose();
    super.dispose();
  }

  void _insertKey(String key) {
    if (key.length > 1) return;
    if (key == '.' && amountController.text.contains('.')) return;
    final text = amountController.text;
    context.read<TokenAmountCalculatorCubit>().setAmount(
      amount: text + key,
      selectedToken: widget.selectedToken,
    );
  }

  void _setAmountControllerText(String text) {
    // no need to format when text end with .
    amountController.text = text.endsWith('.') ? text : text.formatNumber;
    amountController.selection = TextSelection.fromPosition(
      TextPosition(offset: amountController.text.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          const SizedBox(height: Sizes.spaceSmall),
          BlocBuilder<TokenAmountCalculatorCubit, TokenAmountCalculatorState>(
            builder: (context, state) {
              getLogger(
                '_setAmountControllerText',
              ).i('amount builder: ${state.insertedAmount}');
              _setAmountControllerText(state.insertedAmount);
              return Column(
                children: [
                  Form(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: TextFormField(
                      contextMenuBuilder: _contextMenu,
                      controller: amountController,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      cursorWidth: 4,
                      autofocus: false,
                      validator: (value) {
                        final isValid = context
                            .read<TokenAmountCalculatorCubit>()
                            .isValidateAmount(
                              amount: value,
                              selectedToken: widget.selectedToken,
                            );
                        if (isValid) {
                          return null;
                        } else {
                          return l10n.insufficientBalance;
                        }
                      },
                      keyboardType: TextInputType.none,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      cursorRadius: const Radius.circular(4),
                      onChanged: (value) {
                        if (value != amountController.text) {
                          context.read<TokenAmountCalculatorCubit>().setAmount(
                            amount: value,
                            selectedToken: widget.selectedToken,
                          );
                        }
                      },
                      textAlign: TextAlign.start,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(
                            Radius.circular(Sizes.smallRadius),
                          ),
                        ),
                        hintText: '0',
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 5,
                          horizontal: 10,
                        ),
                        suffixText: widget.selectedToken.symbol,
                        suffixStyle: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  UsdValueText(
                    usdValue: state.insertedAmount.isEmpty
                        ? 0
                        : double.parse(state.insertedAmount) *
                              widget.selectedToken.tokenUSDPrice,
                  ),
                  MaxButton(
                    onTap: () {
                      _setAmountControllerText(
                        widget.selectedToken.calculatedBalance,
                      );

                      context.read<TokenAmountCalculatorCubit>().setAmount(
                        amount: amountController.text,
                        selectedToken: widget.selectedToken,
                      );
                    },
                  ),
                ],
              );
            },
          ),
          Expanded(
            child: Container(
              alignment: Alignment.bottomCenter,
              child: SingleChildScrollView(
                child: SizedBox(
                  width: MediaQuery.of(context).size.width * 0.7,
                  height: MediaQuery.of(context).size.width * 0.7,
                  child: LayoutBuilder(
                    builder: (_, constraint) {
                      return NumericKeyboard(
                        allowAction: true,
                        keyboardUIConfig: KeyboardUIConfig(
                          digitShape: BoxShape.rectangle,
                          spacing: 40,
                          digitInnerMargin: EdgeInsets.zero,
                          keyboardRowMargin: EdgeInsets.zero,
                          digitBorderWidth: 0,
                          digitTextStyle: Theme.of(
                            context,
                          ).textTheme.headlineMedium,
                          keyboardSize: constraint.biggest,
                        ),
                        leadingButton: KeyboardButton(
                          digitShape: BoxShape.rectangle,
                          digitBorderWidth: 0,
                          label: '.',
                          semanticsLabel: '.',
                          onTap: _insertKey,
                          allowAction: true,
                        ),
                        trailingButton: KeyboardButton(
                          digitShape: BoxShape.rectangle,
                          digitBorderWidth: 0,
                          semanticsLabel: 'delete',
                          icon: Image.asset(
                            IconStrings.keyboardDelete,
                            width: Sizes.icon2x,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          allowAction: true,
                          onLongPress: (_) {
                            context
                                .read<TokenAmountCalculatorCubit>()
                                .setAmount(
                                  amount: '',
                                  selectedToken: widget.selectedToken,
                                );
                          },
                          onTap: (_) {
                            final text = amountController.text;
                            if (text.isNotEmpty) {
                              String amount = '';
                              if (text.length > 1) {
                                amount = text.substring(0, text.length - 1);
                              }
                              context
                                  .read<TokenAmountCalculatorCubit>()
                                  .setAmount(
                                    amount: amount,
                                    selectedToken: widget.selectedToken,
                                  );
                            }
                          },
                        ),
                        onKeyboardTap: _insertKey,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
