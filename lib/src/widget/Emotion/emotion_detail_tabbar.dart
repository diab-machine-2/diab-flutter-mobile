import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_observer/Observable.dart';
import 'package:flutter_observer/Observer.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/app_setting/firebase_tracking/kpi_body_weight_tracking.dart';
import 'package:medical/src/modal/HbA1C/short_gui.dart';
import 'package:medical/src/repo/HbA1C/HbA1C_client.dart';
import 'package:medical/src/utils/navigator_name.dart';
import 'package:medical/src/widget/Emotion/overview.dart';
import 'package:medical/src/widget/Emotion/widget/emotion_detail.dart';
import 'package:medical/src/widget/HbA1C/widget/description/description.dart';
import 'package:medical/src/widget/base/custom_appbar.dart';
import 'package:medical/src/widget/components/custom_action_descriptipn.dart';
import 'package:medical/src/widget/home/fliter_enum.dart';
import 'package:medical/src/widget/tabbar/action_list_panel.dart';
import 'package:medical/src/widget/tabbar/fillter_bloodSugar_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EmotionDetailTabbarController extends StatefulWidget {
  @override
  _EmotionDetailTabbarControllerState createState() =>
      _EmotionDetailTabbarControllerState();
  static _EmotionDetailTabbarControllerState? of(BuildContext context) {
    final _EmotionDetailTabbarControllerState? navigator =
        context.findAncestorStateOfType<_EmotionDetailTabbarControllerState>();
    return navigator;
  }
}

class _EmotionDetailTabbarControllerState
    extends State<EmotionDetailTabbarController>
    with SingleTickerProviderStateMixin, Observer {
  TabController? _tabController;
  GlobalKey<CustomTabbarImageState> customTabbarKey = GlobalKey();
  GlobalKey<CustomActionDescriptionState> customActionDesKey = GlobalKey();
  GlobalKey<EmotionOverviewControllerState> overViewKey = GlobalKey();
  GlobalKey<EmotionDetailControllerState> detailKey = GlobalKey();

  int periodFilterType = 1;

  ShortGuiModel? des;

  @override
  void initState() {
    super.initState();
    _tabController = new TabController(vsync: this, length: 2, initialIndex: 1);
    Observable.instance.addObserver(this);
    // DartNotificationCenter.subscribe(
    //     channel: 'Emotion_change_data',
    //     observer: this,
    //     onNotification: (_) {
    //       overViewKey.currentState!.reloadData(periodFilterType);
    //       if (detailKey.currentState != null) {
    //         detailKey.currentState!.reloadData(periodFilterType);
    //       }
    //     });
    checkShowDes();
    loadDescription();
    _tabController!.addListener(() {
      if (_tabController!.indexIsChanging) {
        if (_tabController!.index == 1) {
          KpiBodyWeightTracking.clickDetailTab();
          print("tracking KpiBodyWeightTracking.clickDetailTab..");
        }
      }
    });
  }

  @override
  void update(
      Observable observable, String? notifyName, Map<dynamic, dynamic>? map) {
    if (notifyName == 'Emotion_change_data') {
      overViewKey.currentState?.reloadData(periodFilterType);
      detailKey.currentState?.reloadData(periodFilterType);
      // changeIndex(1);
    }
  }

  static bool _isDisposing = false;
  @override
  void dispose() async {
    if (_isDisposing) {
      return; // Already disposing, do nothing
    }
    _isDisposing = true;
    try {
      Observable.instance.removeObserver(this);
      // Add your await statement, it won't be executed concurrently
      await AppSettings.syncDataFromHealthApp();
    } finally {
      _isDisposing = false;
      super.dispose();
    }
  }

  changeIndex(int index) {
    _tabController!.animateTo(index);
  }

  checkShowDes() async {
    Future<SharedPreferences> _prefs = SharedPreferences.getInstance();
    final SharedPreferences prefs = await _prefs;
    final showDes = prefs.getBool('show_des_emo');
    prefs.setBool('show_des_emo', false);
    if (showDes == null || showDes) {
      customActionDesKey.currentState!.showDes();
      customTabbarKey.currentState!.showDescription();
    }
  }

  loadDescription() async {
    des = await HbA1CClient().fetchShortGuide(6);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        Observable.instance
            .notifyObservers([], notifyName: "refresh_activity_tab");
        return true;
      },
      child: Container(
        child: Scaffold(
            resizeToAvoidBottomInset: false,
            appBar: CustomAppBar(
                backgroundColor: R.color.white,
                title: Text(R.string.cam_xuc.tr(),
                    style: TextStyle(
                        fontFamily: 'Montserrat',
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: R.color.textDark)),
                leadingIcon: GestureDetector(
                    onTap: () {
                      showDialog(
                        barrierColor: R.color.color0xff003F38.withOpacity(0.3),
                        useSafeArea: false,
                        context: context,
                        builder: (_) => ActionListPanel(selectedIndex: 6),
                      );
                    },
                    child: Icon(Icons.format_list_bulleted,
                        color: R.color.textDark)),
                actions: [
                  if (des != null)
                    CustomActionDescription(
                      key: customActionDesKey,
                      callback: (value) {
                        // Description.showTooltip(
                        //   context,
                        //   data: des!,
                        //   title:
                        //       R.string.kiem_soat_cam_xuc_benh_tieu_duong.tr(),
                        // );
                        customTabbarKey.currentState!.showDescription();
                      },
                    ),
                  IconButton(
                      icon: Icon(Icons.close, color: R.color.black),
                      onPressed: () {
                        Observable.instance.notifyObservers([],
                            notifyName: "refresh_activity_tab");
                        Navigator.pop(context);
                      }),
                  SizedBox(
                    width: 12,
                  ),
                ]),
            body: Column(children: [
              CustomTabbarImage(
                  key: customTabbarKey,
                  tabController: _tabController,
                  data: des,
                  callback: (periodFilter) {
                    periodFilterType = periodFilter;
                    overViewKey.currentState!.reloadData(periodFilterType);
                    if (detailKey.currentState != null) {
                      detailKey.currentState!.reloadData(periodFilterType);
                    }
                  }),
              Expanded(
                  child: TabBarView(controller: _tabController, children: [
                EmotionOverviewController(key: overViewKey),
                EmotionDetailController(key: detailKey)
              ])),
            ]),
            floatingActionButton: FloatingActionButton(
              onPressed: () {
                _showMaterialDialog();
              },
              child:
                  Image.asset(R.drawable.ic_button_plus, width: 80, height: 80),
            )),
      ),
    );
  }

  _showMaterialDialog() {
    Navigator.pushNamed(context, NavigatorName.add_emo,
        arguments: {'type': 'input', 'id': null});
    // showDialog(
    //   barrierColor: R.color.color0xff003F38.withOpacity(0.8),
    //   useSafeArea: false,
    //   context: context,
    //   builder: (_) => FunkyOverlay(),
    // );
  }
}

class CustomTabbarImage extends StatefulWidget {
  CustomTabbarImage(
      {Key? key,
      required this.tabController,
      this.callback,
      required this.data})
      : super(key: key);

  final ActionFilterCallback? callback;
  final TabController? tabController;
  final ShortGuiModel? data;

  @override
  CustomTabbarImageState createState() => CustomTabbarImageState();
}

class CustomTabbarImageState extends State<CustomTabbarImage> {
  bool showDes = false;

  int clickTime = 0;

  showDescription() async {
    List<int> valueOfClickTime = await AppSettings.getValueOfClickShortGuide();
    clickTime = valueOfClickTime[ScreenList.EMOTION.index];
    clickTime += 1;

    await AppSettings.setValueOfClickShortGuideIndex(
        ScreenList.EMOTION.index, clickTime);
    if (clickTime > 2 && widget.data != null) {
      Description.showTooltip(context,
          data: widget.data!,
          title: R.string.kiem_soat_cam_xuc_benh_tieu_duong.tr());
    }
    showDes = !showDes;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: R.color.white,
      child: Column(
        children: [
          showDes || clickTime >= 2
              ? Padding(
                  padding: EdgeInsets.only(left: 16, right: 16),
                  child: Description(
                    input: false,
                    data: widget.data,
                    titleDetail:
                        R.string.kiem_soat_cam_xuc_benh_tieu_duong.tr(),
                    clickTime: clickTime,
                  ),
                )
              : SizedBox(),
          Row(
              //alignment: Alignment.centerLeft,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TabBar(
                    isScrollable: true,
                    labelColor: R.color.mainColor,
                    labelStyle: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: R.color.mainColor),
                    unselectedLabelColor: R.color.captionColorGray,
                    unselectedLabelStyle:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w400),
                    tabs: [
                      Tab(text: R.string.bieu_do.tr()),
                      Tab(text: R.string.detail.tr()),
                    ],
                    controller: widget.tabController,
                    indicatorColor: R.color.mainColor,
                    indicatorWeight: 3),
                ActionFilter(
                  callback: (periodFilter) {
                    widget.callback!(periodFilter);
                  },
                )
              ]),
        ],
      ),
    );
  }
}

typedef ActionFilterCallback = Function(int);

class ActionFilter extends StatefulWidget {
  final ActionFilterCallback? callback;
  ActionFilter({this.callback});
  @override
  _ActionFilterState createState() => _ActionFilterState();
}

class _ActionFilterState extends State<ActionFilter> {
  String name = R.string.filter_day.tr(args: ['30']);
  int selectedIndex = 2;

  @override
  void initState() {
    loadFilter();
    super.initState();
  }

  void loadFilter() async {
    List<String> filters = await AppSettings.getHomeFilters();
    name = filters[ScreenList.EMOTION.index];
    selectedIndex =
        periodIndexOf(name, fallback: defaultPeriodIndex(ScreenList.EMOTION));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        showActionFilter(context);
      },
      child: Container(
        color: R.color.transparent,
        padding: EdgeInsets.only(top: 8, bottom: 8, left: 8, right: 16),
        child: Row(
          children: [
            Image.asset(R.drawable.ic_filter, width: 24, height: 24),
            SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(name,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: R.color.textDark)),
            ),
          ],
        ),
      ),
    );
  }

  showActionFilter(BuildContext context) {
    showModalBottomSheet(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(15))),
        backgroundColor: R.color.white,
        context: context,
        isScrollControlled: true,
        builder: (context) => FillterBloodPanel(
            selectedIndex: selectedIndex,
            callback: (value, index) async {
              await AppSettings.setHomeFilters(ScreenList.EMOTION.index, value);
              if (index != null) {
                setState(() {
                  name = value;
                  selectedIndex = index;
                });
                widget.callback!(index + 1);
              }
            }));
  }
}
