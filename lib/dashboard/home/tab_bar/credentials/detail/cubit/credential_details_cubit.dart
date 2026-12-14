import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:altme/dashboard/home/tab_bar/credentials/detail/helper_functions/credential_validity.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:jwt_decode/jwt_decode.dart';
import 'package:secure_storage/secure_storage.dart';
import 'package:vc_data_model/vc_data_model.dart';

part 'credential_details_cubit.g.dart';
part 'credential_details_state.dart';

class CredentialDetailsCubit extends Cubit<CredentialDetailsState> {
  CredentialDetailsCubit({
    required this.vcService,
    required this.secureStorageProvider,
    required this.client,
    required this.jwtDecode,
    required this.profileCubit,
  }) : super(const CredentialDetailsState());

  final VcService vcService;
  final SecureStorageProvider secureStorageProvider;
  final DioClient client;
  final JWTDecode jwtDecode;
  final ProfileCubit profileCubit;

  void changeTabStatus(CredentialDetailTabStatus credentialDetailTabStatus) {
    emit(state.copyWith(credentialDetailTabStatus: credentialDetailTabStatus));
  }

  Future<void> verifyCredential(CredentialModel item) async {
    emit(state.copyWith(status: AppStatus.loading));

    final credentialStatus = await credentialValidity(
      item: item,
      profileModel: profileCubit.state.model,
      vcService: vcService,
      client: client,
      jwtDecode: jwtDecode,
    );

    emit(
      state.copyWith(
        credentialStatus: credentialStatus,
        status: AppStatus.idle,
      ),
    );
  }
}
