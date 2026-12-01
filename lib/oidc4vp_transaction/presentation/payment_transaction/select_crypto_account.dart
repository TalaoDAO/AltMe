import 'package:altme/app/shared/shared.dart';
import 'package:altme/dashboard/crypto_account_switcher/crypto_bottom_sheet/widgets/crypto_accont_item.dart';
import 'package:altme/dashboard/drawer/blockchain_settings/manage_accounts/cubit/manage_accounts_cubit.dart';
import 'package:altme/oidc4vp_transaction/presentation/cubit/transaction_data_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class SelectCryptoAccount extends StatelessWidget {
  const SelectCryptoAccount({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ManageAccountsCubit, ManageAccountsState>(
      listener: (context, state) {
        if (state.status == AppStatus.loading) {
          LoadingView().show(context: context);
        } else {
          LoadingView().hide();
        }

        if (state.message != null) {
          AlertMessage.showStateMessage(
            context: context,
            stateMessage: state.message!,
          );
        }
      },
      builder: (context, state) {
        return BlocBuilder<TransactionDataCubit, TransactionDataState>(
          builder: (contextTransaction, stateTransaction) {
            // Create a list of chain_id from decodedTransactions
            final transactionJson =
                stateTransaction.currentTransaction.transactionJson;

            final List<dynamic> chainIdList = [transactionJson['chain_id']];
            return ListView.builder(
              shrinkWrap: true,
              itemCount: state.cryptoAccount.data.length,
              itemBuilder: (BuildContext listViewContext, int index) {
                final cryptoAccount = state.cryptoAccount.data[index];
                if (cryptoAccount.blockchainType == BlockchainType.tezos) {
                  return const SizedBox.shrink();
                }

                /// cryptoAccount.blockchainType.networks contains chainId for
                /// mainet and testnet
                final networks = cryptoAccount.blockchainType.networks;
                networks.removeWhere(
                  (element) => !chainIdList.contains(element.chainId),
                );
                if (networks.isEmpty) {
                  return const SizedBox.shrink();
                }
                final isSelected = state.currentCryptoIndex == index;
                return CryptoAccountItem(
                  cryptoAccountData: cryptoAccount,
                  isSelected: isSelected,
                  listIndex: index,
                  onPressed: () async {
                    await context
                        .read<ManageAccountsCubit>()
                        .setCurrentWalletAccount(index);
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
