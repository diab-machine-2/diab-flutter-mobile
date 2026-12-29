import 'package:bot_toast/bot_toast.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_observer/Observable.dart';
import 'package:flutter_observer/Observer.dart';
import 'package:loadmore/loadmore.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/bloc/notification/notification_bloc.dart';
import 'package:medical/src/modal/error/error_model.dart';
import 'package:medical/src/modal/notification/notification_type.dart';
import 'package:medical/src/repo/notification/notification_client.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/booking_v2/appointments/booking_open_appointment.dart';
import 'package:medical/src/widget/notification/notification_mark_read.dart';
import 'package:medical/src/widget/components/load_more.dart';
import 'package:medical/src/widget/helper/show_message.dart';
import 'package:medical/src/widget/helper/tracking_manager.dart';
import 'package:medical/src/widget/question_answer/all_question_answer/model/question_model.dart';
import 'package:medical/src/widgets/shimmer_box.dart';

import '../../modal/notification/notification_list_model.dart';
import 'notification_sent_label.dart';
import 'package:medical/src/widget/notification/notification_row_parts.dart';
import 'package:medical/src/widgets/api_error_placeholder.dart';

class NotificationController extends StatefulWidget {
  const NotificationController({required this.isRemovealbe});

  final bool? isRemovealbe;

  @override
  NotificationControllerState createState() => NotificationControllerState();
}

class NotificationControllerState extends State<NotificationController>
    with
        AutomaticKeepAliveClientMixin<NotificationController>,
        Observer,
        SingleTickerProviderStateMixin {
  @override
  bool get wantKeepAlive => true;

  late final NotificationBloc _bloc;

  int page = 1;
  bool hasMore = false;
  bool isLoading = false;

  List<String?> readIds = [];
  List<NotificationListModel> model = [];

  late final AnimationController _shimmerController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void initState() {
    super.initState();
    //  if (widget.isRemovealbe != true) {
    Observable.instance.addObserver(this);
    //  }
    firebaseSetup();
    _bloc = NotificationBloc();
    _bloc.add(FetchNotification(isRead: widget.isRemovealbe, page: page));
  }

  Future firebaseSetup() async {
    await TrackingManager.analytics.logScreenView(
        screenName: "notification_center",
        screenClass: "NotificationController");
    AppSettings.currentScreenName = 'notification_center';
  }

  @override
  void update(
      Observable observable, String? notifyName, Map<dynamic, dynamic>? map) {
    if (notifyName == 'read_notification') {
      NotificationListModel notification = map?['notification'];
      if (widget.isRemovealbe == null) {
        setState(() {
          readIds.add(notification.id);
        });
      } else if (widget.isRemovealbe == false) {
        setState(() {
          model.removeWhere((element) => element.id == notification.id);
        });
      } else if (widget.isRemovealbe == true) {
        setState(() {
          notification.isRead = true;
          model.add(notification);
        });
      }
    }
  }

  @override
  void dispose() {
    Observable.instance.removeObserver(this);
    _shimmerController.dispose();
    // Closes any BotToast loading overlay a mid-flight _delete() call may
    // have shown, so it can't survive a back-navigation and get stuck on
    // top of Home forever.
    BotToast.closeAllLoading();
    super.dispose();
  }

  Future<bool> _loadMore() async {
    if (isLoading || !hasMore) {
      return true;
    } else {
      isLoading = true;
      _bloc.add(FetchNotification(isRead: widget.isRemovealbe, page: page));
    }
    return true;
  }

  Future<bool> refresh() async {
    page = 1;
    _bloc.add(FetchNotification(isRead: widget.isRemovealbe, page: page));
    return true;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return BlocProvider<NotificationBloc>.value(
      value: _bloc,
      child: BlocBuilder<NotificationBloc, NotificationState>(
        builder: (BuildContext context, NotificationState state) {
          // With an empty list the error is shown in place (below); a toast
          // only when older notifications stay on screen.
          if (state is NotificationError && model.isNotEmpty) {
            Message.showToastMessage(context, state.message);
          }
          if (state is NotificationLoaded) {
            model = state.model?.models ?? [];
            hasMore = state.model?.hasMore ?? false;
            if (hasMore) {
              page += 1;
            }
            isLoading = false;
          }
          return RefreshIndicator(
            onRefresh: refresh,
            child: Scaffold(
              body: state is NotificationInitial
                  ? _buildNotificationSkeleton()
                  : state is NotificationError && model.isEmpty
                      // Was "Không có thông báo nào" while offline / on a 5xx.
                      // Scrollable so pull-to-refresh still works.
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            ApiErrorPlaceholder(
                                message: state.message, height: 400),
                          ],
                        )
                      : _buildNotificationList(model, state),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNotificationSkeleton() {
    Widget box({double? width, double height = 12, BorderRadius? radius}) {
      return ShimmerBox(
        animation: _shimmerController,
        width: width,
        height: height,
        borderRadius: radius ?? const BorderRadius.all(Radius.circular(6)),
      );
    }

    Widget row() {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: box(radius: BorderRadius.circular(20)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  box(width: 160, height: 15),
                  const SizedBox(height: 10),
                  box(height: 12),
                  const SizedBox(height: 8),
                  box(width: 120, height: 12),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 32, top: 16),
      itemCount: 6,
      separatorBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(left: 16, right: 16),
        child: Container(color: R.color.color0xffE5E5E5, height: 1),
      ),
      itemBuilder: (context, index) => row(),
    );
  }

  Widget _buildNotificationList(
      List<NotificationListModel> model, NotificationState state) {
    return LoadMore(
      onLoadMore: _loadMore,
      isFinish: !hasMore,
      whenEmptyLoad: false,
      delegate: const CustomLoadMoreDelegate(),
      textBuilder: DefaultLoadMoreTextBuilder.english,
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 32, top: 16),
        itemCount: model.isEmpty ? 1 : model.length,
        separatorBuilder: (BuildContext context, int index) {
          return Padding(
            padding: const EdgeInsets.only(left: 16, right: 16),
            child: Container(color: R.color.color0xffE5E5E5, height: 1),
          );
        },
        itemBuilder: (BuildContext context, int index) {
          if (model.isNotEmpty != true) {
            return Container(
              height: MediaQuery.of(context).size.height - 190,
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset(R.drawable.img_notification_empty,
                      width: 235, height: 172),
                  const SizedBox(height: 24),
                  Text(
                    R.string.no_notification.tr(),
                  )
                ]),
              ),
            );
          } else {
            final NotificationListModel notificationModel = model[index];
            bool? isRead = notificationModel.isRead;
            if (!notificationModel.isRead! && (widget.isRemovealbe != true)) {
              final selected = readIds
                  .indexWhere((element) => element == notificationModel.id);
              if (selected != -1) {
                isRead = true;
              }
            }

            return GestureDetector(
              onTap: () {
                _onTapNotify(notificationModel);
              },
              child: widget.isRemovealbe != true
                  ? _buildSingleNotification(notificationModel, isRead)
                  : Dismissible(
                      key: ValueKey(notificationModel.id),
                      direction: DismissDirection.endToStart,
                      confirmDismiss: (_) async {
                        _showDialogDelete(context, notificationModel);
                        return false;
                      },
                      background: _buildDismissBg(),
                      child:
                          _buildSingleNotification(notificationModel, isRead),
                    ),
            );
          }
        },
      ),
    );
  }

  Widget _buildSingleNotification(NotificationListModel model, bool? isRead) {
    return Container(
      color: R.color.transparent,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NotificationRowIcon(model),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            model.title!,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: R.color.black),
                          ),
                        ),
                        if (isRead != true)
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: R.color.greenGradientTop,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          )
                      ],
                    ),
                  ),
                  NotificationRowText(model),
                  if (notificationSentLabel(model.sentDateTime) case final sent?)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        sent,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: R.color.gray),
                      ),
                    ),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  void _onTapNotify(NotificationListModel model) {
    if ((widget.isRemovealbe != true) && !model.isRead!) {
      markNotificationRead(model);
    }
    final bookingId = model.bookingAppointmentId;
    if (bookingId != null) {
      openBookingAppointment(Navigator.of(context), bookingId);
      return;
    }

    if (model.calendarId == null) {
      switch (model.actionType) {
        case NotificationActionType.redirect_to_activity_tab:
          Navigator.pushReplacementNamed(context, NavigatorName.tabbar,
              arguments: {
                'id': model.id,
                'isRedirectFromNotification': true,
              });
          break;
        case NotificationActionType.redirect_to_url:
          Navigator.pushNamed(context, NavigatorName.notification_detail,
              arguments: {
                'id': model.notificationId ?? '',
                'communicationId': model.id
              });
          break;
        case NotificationActionType.add_reminder:
          Navigator.pushNamed(context, NavigatorName.add_reminder,
              arguments: {'type': 'update', 'id': model.id});
          break;
        case NotificationActionType.add_blood_sugar:
          Navigator.pushNamed(context, NavigatorName.add_blood_sugar_new,
              arguments: {'type': 'input', 'id': model.id});
          break;
        case NotificationActionType.none:
          break;
        case NotificationActionType.share_profile:
          break;
        case NotificationActionType.redirect_date_detail:
          break;
        case NotificationActionType.redirect_survey:
          break;
        case NotificationActionType.register_referral_success:
          Navigator.pushNamed(context, NavigatorName.voucher_list,
              arguments: {'type': 'input', 'voucherId': model.surveyId});
          break;
        case NotificationActionType.doctor_answer_question:
          QuestionModel questionModel = QuestionModel(id: model.surveyId);
          Navigator.pushNamed(context, NavigatorName.question_detail,
              arguments: {'questionModel': questionModel, 'isAll': true});
          break;
        case NotificationActionType.redirect_to_webinar:
        case NotificationActionType.join_webinar_now:
          // Not yet supported from the in-app notification list (no
          // webinarId/webinarLink on NotificationListModel) — only the
          // FCM tap path (NotificationManager.navigateNotification) handles these.
          break;
      }
    }

    // switch (model.actionType) {
    //   case NotificationActionType.redirect_to_activity_tab:
    //     Navigator.pushReplacementNamed(context, NavigatorName.tabbar, arguments: {
    //       'id': model.id,
    //       'isRedirectFromNotification': true,
    //     });
    //   //  Navigator.pushNamed(context, NavigatorName.notification_detail,
    //   //      arguments: {'id': model.notificationId ?? '', 'communicationId': model.id});
    //     break;
    //   case NotificationActionType.redirect_to_url:
    //     Navigator.pushNamed(context, NavigatorName.notification_detail,
    //         arguments: {'id': model.notificationId ?? '', 'communicationId': model.id});
    //     break;
    //   case NotificationActionType.add_reminder:
    //     Navigator.pushNamed(context, NavigatorName.add_reminder,
    //         arguments: {'type': 'update', 'id': model.id});
    //     break;
    //   case NotificationActionType.add_blood_sugar:
    //     Navigator.pushNamed(context, NavigatorName.add_blood_sugar,
    //         arguments: {'type': 'input', 'id': model.id});
    //     break;
    //   case NotificationActionType.none:
    //     break;
    //   case NotificationActionType.share_profile:
    //     break;
    //   case NotificationActionType.redirect_date_detail:
    //     break;
    // }
  }

  _showDialogDelete(BuildContext context, NotificationListModel model) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          contentPadding: const EdgeInsets.all(0),
          content: Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(R.drawable.ic_earse, width: 64, height: 64),
                    Padding(
                      padding: const EdgeInsets.only(top: 16.0),
                      child: Text(
                        R.string.mes_detele_notificaiton.tr(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: R.color.textDark,
                            fontSize: 16,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 16.0),
                      child: Text(R.string.mes_detele_notificaiton.tr(),
                          textAlign: TextAlign.center,
                          style: R.style.normalTextStyle),
                    ),
                    Container(
                      margin: const EdgeInsets.only(top: 16),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  Navigator.pop(context);
                                },
                                child: Container(
                                  height: 43,
                                  decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(200),
                                      color: R.color.grayBorder),
                                  child: Center(
                                    child: Text(
                                      R.string.later.tr(),
                                      style: TextStyle(
                                          color: R.color.textDark,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  _delete(model);
                                  Navigator.pop(context);
                                },
                                child: Container(
                                  height: 43,
                                  decoration: BoxDecoration(
                                    color: R.color.red,
                                    borderRadius: BorderRadius.circular(200),
                                  ),
                                  child: Center(
                                    child: Text(
                                      R.string.delete.tr(),
                                      style: TextStyle(
                                          color: R.color.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                    icon: Icon(Icons.close, color: R.color.color0xffBEC0C8),
                    onPressed: () {
                      Navigator.pop(context);
                    }),
              )
            ],
          ),
        );
      },
    );
  }

  _delete(NotificationListModel model) async {
    try {
      BotToast.showLoading();
      await NotificationClient()
          .deleteNotification(model.notificationId, model.messageType);
      refresh();
      BotToast.closeAllLoading();
    } catch (e, _) {
      BotToast.closeAllLoading();
      if (e is Error) {
        Message.showToastMessage(context, e.message);
      } else {
        Message.showToastMessage(
          context,
          e.toString(),
        );
      }
    }
  }

  Widget _buildDismissBg() {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
          color: R.color.color0xffFF5552,
          borderRadius: BorderRadius.circular(8)),
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Image.asset(R.drawable.ic_trash2, width: 24, height: 24),
          const SizedBox(height: 4),
          Text(R.string.detele_notificaiton.tr(),
              style:
                  TextStyle(color: R.color.white, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
