import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:medical/src/modal/home/last_reading.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/chc/chc_booking_page.dart';
import 'package:medical/src/chc/chc_link_parser.dart';
import 'package:medical/src/model/repository/weight_repository.dart';
import 'package:medical/src/model/bcb_campaign/bcb_exam_result_model.dart';
import 'package:medical/src/model/bcb_campaign/bcb_partner_schedule_model.dart';
import 'package:medical/src/model/bcb_campaign/bcb_selected_wish_slot.dart';
import 'package:medical/src/model/response/booking/booking_catalog.dart';
import 'package:medical/src/model/response/my_benefit_response.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_detail_page.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_appointment_list_page.dart';
import 'package:medical/src/widget/booking_v2/booking_v2_flow_page.dart';
import 'package:medical/src/utils/const.dart';
import 'package:medical/src/widget/BloodSugar/widget/blood_sugar_image_capture.dart';
import 'package:medical/src/widget/booking_clinic/booking_clinic_page.dart';
import 'package:medical/src/widget/BloodPressure/bloodpressure_result.dto.dart';
import 'package:medical/src/widget/booking_doctor/booking_doctor_page.dart';
import 'package:medical/src/widget/Bmi/bloc/bmi_bloc.dart';
import 'package:medical/src/widget/Bmi/bloc/bmi_input_bloc.dart';
import 'package:medical/src/widget/Bmi/views/add_bmi/add_bmi_page.dart';
import 'package:medical/src/widget/Bmi/views/add_bmi/revise_weight_page.dart';
import 'package:medical/src/widget/Bmi/views/bmi_instruction/bmi_instruction_page.dart';
import 'package:medical/src/widget/Bmi/views/bmi_on_boarding/bmi_on_boarding_page.dart';
import 'package:medical/src/widget/Bmi/views/bmi_overview.dart/bmi_overview_page.dart';
import 'package:medical/src/widget/Bmi/views/bmi_statistical_data/bmi_statistical_data_page.dart';
import 'package:medical/src/widget/dsmes_appointment/dsmes_appointment_page.dart';
import 'package:medical/src/widget/medicine/medicine_check_page.dart';
import 'package:medical/src/widget/medicine/photo_picker_page.dart';
import 'package:medical/src/widget/medicine/prescription_add_page.dart';
import 'package:medical/src/widget/medicine/tutorial_page.dart';
import 'package:medical/src/widget/meeting/meeting_prepare_page.dart';
import 'package:medical/src/widget/my_plan_screens/activity_tab/create_goal/create_goal.dart';
import 'package:medical/src/widget/subscription/pages/paywall_screen.dart';
import 'package:medical/src/widget/utilities/utilities_page.dart';
import 'package:medical/src/widget/phone_update/update_phone_number_page.dart';
import 'package:medical/src/widget/phone_update/confirm_phone_verify_otp_page.dart';
import 'package:medical/src/widget/profile/cancellation_refund_policy.dart';
import 'package:medical/src/widget/bcb_campaign/bcb_campaign_confirmation_screen.dart';
import 'package:medical/src/widget/bcb_campaign/bcb_select_partner_screen.dart';
import 'package:medical/src/widget/bcb_campaign/bcb_select_wish_slots_screen.dart';
import 'package:medical/src/widget/bcb_campaign/campaign_test_result_detail_screen.dart';
import 'package:medical/src/widget/bcb_campaign/campaign_test_result_screen.dart';
import 'package:medical/src/widget/bcb_campaign/bcb_detail_appointment_screen.dart';
import 'package:medical/src/widget/benefit/benefit_appointment_history_page.dart';
import 'package:medical/src/widget/benefit/benefit_booking_detail_page.dart';
import 'package:medical/src/widget/benefit/benefit_page.dart';
import 'package:medical/src/widget/benefit/benefit_introduce_bundle_page.dart';
import 'package:medical/src/widget/benefit/benefit_medication_order_detail_page.dart';
import 'package:medical/src/widget/benefit/benefit_partner_intro_page.dart';
import 'package:medical/src/widget/benefit/benefit_my_voucher_page.dart';
import 'package:medical/src/widget/benefit/benefit_service_intro_page.dart';
import 'package:medical/src/widget/benefit/benefit_service_request_cubit.dart';
import 'package:medical/src/widget/dsmes_appointment/dsmes_appointment_cubit.dart';
import 'package:medical/src/widget/dsmes_appointment/model/dsmes_appointment_model.dart';
import 'package:medical/src/widget/dsmes_appointment/pages/dsmes_booking_detail.dart';
import 'package:medical/src/model/repository/app_repository.dart';

import 'modal/food/food_model.dart';
import 'utils/navigator_name.dart';
import 'widget/BloodPressure/add_bloodpressure_result.dart';
import 'widget/BloodPressure/bloodPressure_detail_listing.dart';
import 'widget/BloodPressure/intro/bloodpressure_intro_1st_page.dart';
import 'widget/BloodPressure/intro/bloodpressure_intro_2nd_page.dart';
import 'widget/BloodSugar/add_bloodSugar_result.dart';
import 'widget/BloodSugar/bloodSugar_detail.dart';
import 'widget/BloodSugar/bloodSugar_result.dto.dart';
import 'widget/Food/add_food_result.dart';
import 'widget/Food/confirm_gen_food.dart';
import 'widget/Food/daily_nutrition/daily_nutrition.dart';
import 'widget/Food/food_image_capture.dart';
import 'widget/Food/food_result.dto.dart';
import 'widget/food_menu_screens/food_menu/food_menu.dart';
import 'widget/glucose_intro/glucose_intro_1st_page.dart';
import 'widget/glucose_intro/glucose_intro_2nd_page.dart';
import 'widget/home/schema/home_schema.dart';
import 'widget/medicine/capture_prescription_page.dart';
import 'widget/medicine/medicine_add_page.dart';
import 'widget/medicine/medicine_search_page.dart';
import 'widget/medicine/onboarding_page.dart';
import 'widget/medicine/prescription_list_page.dart';
import 'widget/medicine/prescription_remind_page.dart';
import 'widget/tabbar/tabbar_v2.dart';

class AppRoutes {
  static Route<dynamic>? tryGenerateNewRoutes(RouteSettings settings) {
    Widget? page;
    switch (settings.name) {
      // Override tabbar + home to new UI
      case NavigatorName.tabbar:
        {
          String sharedCode = '';
          bool isRedirectFromNotification = false;
          if (settings.arguments != null) {
            if (settings.arguments is String) {
              sharedCode = settings.arguments! as String;
            } else if (settings.arguments is Map<String, dynamic>) {
              final data = settings.arguments as Map<String, dynamic>?;
              isRedirectFromNotification = data?['isRedirectFromNotification'] ?? false;
            }
          }

          // Wrap with Weight (BMI) Bloc
          page = BlocProvider(
            create: (_) => BmiBloc(WeightRepository.instance),
            child: TabbarController(
              sharedCode: sharedCode,
              isRedirectFromNotification: isRedirectFromNotification,
            ),
          );
          break;
        }
      case NavigatorName.food_menu:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          // empty goal
          page = FoodMenuPage(
            smartGoal: data?['smartGoal'],
          );
          break;
        }
      case NavigatorName.utilities:
        {
          final utilities = settings.arguments as List<HomeUtilityData>;
          page = UtilitiesPage(utilities: utilities);
          break;
        }
      case NavigatorName.add_nutrition:
        {
          page = DailyNutritionPage(type: "input", id: null);
          break;
        }
      case NavigatorName.add_goal:
        {
          page = CreateGoalPage(AppSettings.smartGoalDayList);
          break;
        }
      case NavigatorName.meeting_prepare:
        {
          page = MeetingPreparePage();
          break;
        }
      case NavigatorName.dsmes_booking:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          page = DsmesAppointmentPage(
            pendingOnlineDeeplink: data?['pendingOnlineDeeplink'],
            pendingClinicId: data?['pendingClinicId'],
            pendingMode: data?['pendingMode'],
          );
          break;
        }
      case NavigatorName.booking_clinic:
        {
          final args = settings.arguments as Map<String, dynamic>?;
          page = BookingClinicPage(
            isExamination: args?['isExamination'] ?? false,
            isExaminationAtClinic: args?['isExaminationAtClinic'] ?? false,
            examinationClinicId: args?['examinationClinicId'],
            examinationType: args?['examinationType'],
            smartGoalId: args?['smartGoalId'],
            smartGoalExecuteDayTimes: args?['smartGoalExecuteDayTimes'],
            smartGoalAppointmentDate: args?['smartGoalAppointmentDate'],
          );
          break;
        }
      case NavigatorName.booking_doctor:
        {
          page = BookingDoctorPage();
          break;
        }
      case NavigatorName.add_blood_sugar_result:
        page = PageAddBloodSugarResult(
            data: settings.arguments as BloodSugarResultDto);
        break;
      case NavigatorName.add_food_result:
        page = PageAddFoodResult(data: settings.arguments as FoodResultDto);
        break;
      case NavigatorName.glucose_intro_1st_page:
        final data = settings.arguments as Map<String, dynamic>?;
        page = GlucoseIntro1stPage(
          goalId: data?['goalId'],
        );
        break;
      case NavigatorName.glucose_intro_2nd_page:
        page = GlucoseIntro2ndPage();
        break;
      case NavigatorName.detail_blood_sugar_listing:
        final data = settings.arguments as Map<String, dynamic>?;
        page = BloodSugarDetailController(
          glucoseID: data?['glucoseID'],
          initPeriodFilterType: data?['initPeriodFilterType'],
          glucoseDistributionType: data?['glucoseDistributionType'],
        );
        break;
      case NavigatorName.blood_sugar_image_capture:
        page = BloodSugarImageCapture();
        break;
      case NavigatorName.paywall_screen:
        {
          page = PaywallScreen();
          break;
        }
      // ~ Huyet Ap (mới) ~
      case NavigatorName.blood_pressure_intro_1st_page:
        final data = settings.arguments as Map<String, dynamic>?;
        page = BloodPressureIntro1stPage(
          goalId: data?['goalId'],
        );
        break;
      case NavigatorName.blood_pressure_intro_2nd_page:
        page = BloodPressureIntro2ndPage();
        break;
      case NavigatorName.add_bloodpressure_result:
        page = PageAddBloodPressureResult(
            data: settings.arguments as BloodPressureResultDto);
        break;
      case NavigatorName.detail_bloodpressure_listing:
        final data = settings.arguments as Map<String, dynamic>?;
        page = BloodPressureDetailListingController(
          initBloodPressureID: data?['initBloodPressureID'],
          initPeriodFilterType: data?['initPeriodFilterType'],
          initBloodPressureRangeType: data?['initBloodPressureRangeType'],
        );
        break;
      // ~ END: Huyet Ap (mới) ~
      // 00 -- 00
      // ~ Dinh Duong (mới) ~
      case NavigatorName.confirm_food:
        final data = settings.arguments as Map<String, dynamic>?;
        page = ConfirmGeneratedFood(
          generatedFoods: (data?['foods'] ?? []) as List<FoodModel>,
          timeframe: data?['timeframe'] ?? '-',
          timeframeId: data?['timeframeId'] ?? '-',
          files:
              data?['files'] != null ? List<String>.from(data!['files']) : [],
          mealScoreData: data?['mealScoreData'] as Map<String, dynamic>?,
          isManualInput: data?['isManualInput'] == true,
          goalId: data?['goalId'],
        );
        break;
      case NavigatorName.food_image_capture:
        final data = settings.arguments as Map<String, dynamic>?;
        page = FoodImageCapture(
          timeframe: data?['timeframe'] ?? '-',
          timeframeId: data?['timeframeId'] ?? '-',
          goalId: data?['goalId'],
        );
        break;
      // ~ END: Dinh Duong (mới) ~
      case NavigatorName.add_bmi:
        final data = settings.arguments as Map<String, dynamic>?;
        page = (data?[BmiOnBoardingPage.bmiBlocKey] != null)
            ? BlocProvider<BmiBloc>.value(
                value: data?[BmiOnBoardingPage.bmiBlocKey],
                child: BmiOnBoardingPage(
                  type: data?['type'],
                  id: data?['id'],
                  goalId: data?['goalId'],
                  isCurrentBmi: data?['isCurrentBmi'],
                  lastReading: LastReading.fromArgs(data),
                ),
              )
            : BlocProvider<BmiBloc>(
                create: (_) => BmiBloc(WeightRepository.instance),
                child: BmiOnBoardingPage(
                  type: data?['type'],
                  id: data?['id'],
                  goalId: data?['goalId'],
                  isCurrentBmi: data?['isCurrentBmi'],
                  lastReading: LastReading.fromArgs(data),
                ),
              );
      case NavigatorName.bmiInputPage:
        final data = settings.arguments as Map<String, dynamic>?;
        page = MultiBlocProvider(
          providers: [
            BlocProvider<BmiInputBloc>(
              create: (_) => BmiInputBloc(WeightRepository.instance),
            ),
            (data?[AddBmiPage.bmiBlocKey] != null)
                ? BlocProvider<BmiBloc>.value(
                    value: data?[AddBmiPage.bmiBlocKey],
                  )
                : BlocProvider<BmiBloc>(
                    create: (_) => BmiBloc(WeightRepository.instance),
                  ),
          ],
          child: AddBmiPage(goalId: data?['goalId']),
        );
      case NavigatorName.bmiReviseRecordPage:
        final data = settings.arguments as Map<String, dynamic>?;
        page = MultiBlocProvider(
          providers: [
            BlocProvider<BmiInputBloc>(
              create: (_) => BmiInputBloc(WeightRepository.instance),
            ),
            BlocProvider<BmiBloc>.value(
              value: data?[ReviseWeightPage.bmiBlocKey],
            )
          ],
          child: const ReviseWeightPage(),
        );
      case NavigatorName.bmiOverviewPage:
        final data = settings.arguments as Map<String, dynamic>?;

        page = MultiBlocProvider(
          providers: [
            BlocProvider<BmiInputBloc>.value(
              value: data?[BmiOverviewPage.bmiInputBlocKey],
            ),
            BlocProvider<BmiBloc>.value(
              value: data?[AddBmiPage.bmiBlocKey],
            )
          ],
          child: const BmiOverviewPage(),
        );
      case NavigatorName.bmiHistoricalPage:
        final data = settings.arguments as Map<String, dynamic>?;
        page = BlocProvider<BmiBloc>.value(
          value: data?[BmiStatisticalDataPage.bmiBlocKey],
          child: const BmiStatisticalDataPage(),
        );
      case NavigatorName.bmiInstructionPage:
        final data = settings.arguments as Map<String, dynamic>?;
        page = BlocProvider<BmiBloc>.value(
          value: data?[BmiInstructionPage.bmiBlocKey],
          child: const BmiInstructionPage(),
        );
      // end region weight
      // Phone Update Flow
      case NavigatorName.update_phone_number:
        page = UpdatePhoneNumberPage();
        break;
      case NavigatorName.confirm_phone_verify_otp:
        final data = settings.arguments as Map<String, dynamic>?;
        page = ConfirmPhoneNumberVerifyOTPPage(
          phone: data?['phone'] ?? '',
          isPhoneNumberExist: data?['isPhoneNumberExist'] ?? false,
        );
        break;
      case NavigatorName.cancellation_refund_policy:
        page = CancellationRefundPolicyController();
        break;

      // Lịch dùng thuốc

      case NavigatorName.medicine_check:
        page = MedicineCheckPage();
        break;
      case NavigatorName.medicine:
        page = OnboardingPage();
        break;
      case NavigatorName.medicine_tutorial:
        page = TutorialPage();
        break;
      case NavigatorName.prescription_capture:
        page = CapturePrescriptionPage();
        break;
      case NavigatorName.medicine_photo_picker:
        page = PhotoPickerPage();
        break;
      case NavigatorName.medicine_search:
        final data = settings.arguments as Map<String, dynamic>?;
        final mode = data?['mode'] as MedicineMode?;
        final index = data?['index'];
        page = MedicineSearchPage(medicineMode: mode, index: index);
        break;
      case NavigatorName.medicine_add:
        final data = settings.arguments as Map<String, dynamic>?;
        final mode = data?['mode'] as MedicineMode?;
        final medicineItem = data?['medicineItem'];
        final medicine = data?['medicine'];
        final index = data?['index'];
        final isFromReuse = data?['isReuse'] as bool? ?? false;
        page = MedicineAddPage(
          medicineMode: mode,
          medicineTablet: medicineItem,
          medicine: medicine,
          index: index,
          isFromReuse: isFromReuse,
        );
        break;
      case NavigatorName.prescription_add:
        final data = settings.arguments as Map<String, dynamic>?;
        final mode = data?['mode'] as PrescriptionMode?;
        final medicineItem = data?['medicineItem'];
        final medicineItems = data?['medicineItems'];
        final prescription = data?['prescription'];
        page = PrescriptionAddPage(
          prescriptionMode: mode,
          medicineItem: medicineItem,
          medicineItems: medicineItems,
          prescription: prescription,
        );
        break;
      case NavigatorName.prescription_remind:
        final data = settings.arguments as Map<String, dynamic>?;
        final prescription = data?['prescription'];
        final paths = data?['paths'];
        page = PrescriptionRemindPage(prescription: prescription, paths: paths);
        break;
      case NavigatorName.prescription:
        final prescriptionData = settings.arguments as Map<String, dynamic>?;
        final initialBottomIndex =
            prescriptionData?['initialBottomIndex'] as int?;
        page = PrescriptionListPage(initialBottomIndex: initialBottomIndex);
        break;

      // ~ END: Lịch dùng thuốc ~

      // CHC revamp (T-332)
      case NavigatorName.chc_booking:
        {
          final link = settings.arguments;
          // Gọi không kèm link hợp lệ: trang trống an toàn (có nút back).
          page = link is ChcLink
              ? ChcBookingPage(link: link, parser: ChcLinkParser.fromConfig())
              : const ChcBookingPage.invalid();
          break;
        }

      // BCB Bundle Campaign
      case NavigatorName.bcb_select_partner:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          final id = data?['bcbCampaignId'] as String?;
          if (id == null || id.isEmpty) break;
          final name = data?['bcbCampaignName'] as String?;
          page = BcbSelectPartnerScreen(
            bcbCampaignId: id,
            bcbCampaignName: name,
            isReschedule: data?['isReschedule'] as bool? ?? false,
            appointmentId: data?['appointmentId'] as String?,
            currentSlotId: data?['currentSlotId'] as String?,
            fromBenefitHistory: data?['fromBenefitHistory'] as bool? ?? false,
          );
          break;
        }
      case NavigatorName.bcb_form:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          final id = data?['bcbCampaignId'] as String?;
          if (id == null || id.isEmpty) break;
          final name = data?['bcbCampaignName'] as String?;
          page = BcbSelectWishSlotsScreen(
            bcbCampaignId: id,
            bcbCampaignName: name,
          );
          break;
        }
      case NavigatorName.bcb_campaign_confirmation:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          final id = data?['bcbCampaignId'] as String?;
          final selected = data?['selectedWishSlot'] as BcbSelectedWishSlot?;
          if (id == null || id.isEmpty || selected == null) break;
          page = BcbCampaignConfirmationScreen(
            bcbCampaignId: id,
            bcbCampaignName: data?['bcbCampaignName'] as String?,
            scheduleDays:
                (data?['scheduleDays'] as List<BcbPartnerScheduleDay>?) ??
                    const [],
            selectedWishSlot: selected,
            initialDoctorNote: data?['initialDoctorNote'] as String?,
          );
          break;
        }
      case NavigatorName.view_test_result:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          final campaignId = data?['campaignId'] as String?;
          page = CampaignTestResultScreen(campaignId: campaignId);
          break;
        }
      case NavigatorName.campaign_test_result_detail:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          final result = data?['result'] as BcbExamResultModel?;
          if (result == null) break;
          page = CampaignTestResultDetailScreen(result: result);
          break;
        }
      case NavigatorName.bcb_detail_appointment:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          final campaignId = data?['campaignId'] as String?;
          final fromBenefitHistory =
              data?['fromBenefitHistory'] as bool? ?? false;
          page = BcbDetailAppointmentScreen(
            campaignId: campaignId,
            fromBenefitHistory: fromBenefitHistory,
          );
          break;
        }
      case NavigatorName.benefit_page:
        {
          final data = settings.arguments as Map<String, dynamic>?;
          final bookingType = data?['bookingType'] as String? ??
              Const.BENEFIT_BOOKING_AT_CLINIC;
          final specialtyName = data?['specialtyName'] as String?;
          final specialtyId = data?['specialtyId'] as int?;
          final clinicId = data?['clinicId'] as int?;
          final itemId = data?['itemId'] as String?;
          final itemType = data?['itemType'] as int?;
          page = BenefitPage(
            bookingType: bookingType,
            specialtyName: specialtyName,
            specialtyId: specialtyId,
            clinicId: clinicId,
            itemId: itemId,
            itemType: itemType,
          );
          break;
        }

      case NavigatorName.benefit_introduce_bundle:
        page = const BenefitIntroduceBundlePage();
        break;

      case NavigatorName.dsmes_booking_detail:
        {
          final args = settings.arguments as Map<String, dynamic>?;
          if (args == null) break;
          final bookingCubit = DsmesAppointmentCubit(AppRepository());
          page = BlocProvider<DsmesAppointmentCubit>.value(
            value: bookingCubit,
            child: DsmesBookingDetail(
              serviceType: args['serviceType'] as String? ?? '',
              appointment: args['appointment'] as DsmesAppointment?,
              appointmentId: args['appointmentId'] as int?,
              branchId: args['branchId'] as int?,
              bookingType: args['bookingType'] as String? ?? '',
            ),
          );
          break;
        }

      case NavigatorName.benefit_medicine_intro:
        {
          final args = settings.arguments as Map<String, dynamic>?;
          page = BenefitServiceIntroPage(
            serviceType: BenefitServiceType.medicine,
            itemId: args?['itemId'] as String?,
            itemType: args?['itemType'] as int?,
          );
          break;
        }

      case NavigatorName.benefit_lab_test_intro:
        {
          final args = settings.arguments as Map<String, dynamic>?;
          page = BenefitServiceIntroPage(
            serviceType: BenefitServiceType.labTest,
            itemId: args?['itemId'] as String?,
            itemType: args?['itemType'] as int?,
          );
          break;
        }

      case NavigatorName.benefit_appointment_history:
        page = const BenefitAppointmentHistoryPage();
        break;

      case NavigatorName.benefit_medication_order_detail:
        {
          final args = settings.arguments as Map<String, dynamic>?;
          if (args == null) break;
          page = BenefitMedicationOrderDetailPage(
            order: args['order'],
          );
          break;
        }

      case NavigatorName.benefit_partner_intro:
        {
          final args = settings.arguments as Map<String, dynamic>?;
          page = BenefitPartnerIntroPage(
            item: args?['item'] as MyBenefitItem?,
          );
          break;
        }

      case NavigatorName.benefit_my_voucher:
        page = const BenefitMyVoucherPage();
        break;

      case NavigatorName.benefit_booking_detail:
        {
          final args = settings.arguments as Map<String, dynamic>?;
          if (args == null) break;
          final bookingCubit = DsmesAppointmentCubit(AppRepository());
          page = BlocProvider<DsmesAppointmentCubit>.value(
            value: bookingCubit,
            child: BenefitBookingDetailPage(
              serviceType: args['serviceType'] as String? ?? '',
              appointment: args['appointment'] as DsmesAppointment?,
              appointmentId: args['appointmentId'] as int?,
              branchId: args['branchId'] as int?,
              bookingType: args['bookingType'] as String? ?? '',
              previousRoute: args['previousRoute'] as String?,
              branchAddress: args['branchAddress'] as String?,
            ),
          );
          break;
        }

      case NavigatorName.booking_v2:
        {
          // Each entry point opens one happy flow: `{'mode': BookingMode}`,
          // plus `specialtyId` (or `specialtyNames`) / `clinicId` from a
          // specialty or clinic page (those steps are then skipped), and `entryCheck` (Future<bool>)
          // when the entry point is still checking the user may book.
          final args = settings.arguments as Map<String, dynamic>?;
          final mode = args?['mode'] as BookingMode?;
          if (mode == null) break;
          page = BookingV2FlowPage(
            mode: mode,
            specialtyId: args?['specialtyId'] as String?,
            specialtyNames:
                args?['specialtyNames'] as List<String>? ?? const [],
            clinicId: args?['clinicId'] as String?,
            entryCheck: args?['entryCheck'] as Future<bool>?,
          );
          break;
        }

      case NavigatorName.booking_v2_appointments:
        {
          // `{'withOrders': true}` from "Quyền lợi".
          final args = settings.arguments as Map<String, dynamic>?;
          page = BookingAppointmentListPage(
            orderRepository:
                args?['withOrders'] == true ? AppRepository() : null,
          );
          break;
        }

      case NavigatorName.booking_v2_appointment:
        {
          // `{'id': String}`, from a notification or a deep link.
          final args = settings.arguments as Map<String, dynamic>?;
          final id = args?['id'] as String?;
          if (id == null) break;
          page = BookingAppointmentDetailPage(id: id);
          break;
        }

      default:
        break;
    }
    return page != null
        ? MaterialPageRoute(settings: settings, builder: (_) => page!)
        : null;
  }
}
