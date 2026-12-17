import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_observer/Observable.dart';
import 'package:flutter_observer/Observer.dart';
import 'package:medical/res/R.dart';
import 'package:medical/src/app_setting/app_setting.dart';
import 'package:medical/src/app_setting/firebase_tracking/kpi_hba1c_tracking.dart';
import 'package:medical/src/modal/HbA1C/short_gui.dart';
import 'package:medical/src/repo/HbA1C/HbA1C_client.dart';
import 'package:medical/src/widget/HbA1C/hba1c_detail.dart';
import 'package:medical/src/widget/HbA1C/overview.dart';
import 'package:medical/src/widget/HbA1C/widget/description/description.dart';
import 'package:medical/src/widget/HbA1C/widget/hba1c_filter.dart';
import 'package:medical/src/widget/HbA1C/hba1c_functions.dart';
import 'package:medical/src/widget/base/custom_appbar.dart';
import 'package:medical/src/widget/components/custom_action_descriptipn.dart';
import 'package:medical/src/widget/home/fliter_enum.dart';
import 'package:medical/src/widget/tabbar/action_list_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Hba1cDetailTabbarController extends StatefulWidget {
  @override
  _Hba1cDetailTabbarControllerState createState() =>
      _Hba1cDetailTabbarControllerState();

  static _Hba1cDetailTabbarControllerState? of(BuildContext context) {
    final _Hba1cDetailTabbarControllerState? navigator =
        context.findAncestorStateOfType<_Hba1cDetailTabbarControllerState>();
    return navigator;
  }
}

class _Hba1cDetailTabbarControllerState
    extends State<Hba1cDetailTabbarController>
    with SingleTickerProviderStateMixin, Observer {
  TabController? _tabController;
  GlobalKey<CustomTabbarImageState> customTabbarKey = GlobalKey();
  GlobalKey<CustomActionDescriptionState> customActionDesKey = GlobalKey();

  GlobalKey<HbA1COverviewControllerState> overviewKey = GlobalKey();
  GlobalKey<HbA1CDetailControllerState> detailKey = GlobalKey();

  bool isClicked = false;
  ShortGuiModel? des;

  int periodFilterType = 1; // Default to 1 (6 months)
  bool _argsInitialized = false;

  @override
  void initState() {
    super.initState();
    _tabController = new TabController(vsync: this, length: 2);
    Observable.instance.addObserver(this);
    // DartNotificationCenter.subscribe(
    //     channel: 'hba1c_change_data',
    //     observer: this,
    //     onNotification: (_) {
    //       overviewKey.currentState!.reloadData(periodFilterType);
    //       detailKey.currentState!.refresh();
    //     });

    checkShowDes();
    loadDescription();
    _tabController!.addListener(() {
      if (_tabController!.indexIsChanging) {
        if (_tabController!.index == 1) {
          KpiHba1cTracking.clickDetailTab();
          print("tracking KpiHba1cTracking.clickDetailTab()");
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_argsInitialized) return;
    // Get arguments from navigation if available
    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    if (args != null && args['initPeriodFilterType'] != null) {
      // Map UI index to API trendType:
      // 0 (Tất cả) -> 1, 1 (6 tháng) -> 1, 2 (12 tháng) -> 2, 3 (24 tháng) -> 3
      int uiIndex = args['initPeriodFilterType'];
      periodFilterType = uiIndex == 0 ? 1 : uiIndex;
    }
    _argsInitialized = true;
  }

  @override
  void update(
      Observable observable, String? notifyName, Map<dynamic, dynamic>? map) {
    if (notifyName == 'hba1c_change_data') {
      overviewKey.currentState!.reloadData(periodFilterType);
      if (detailKey.currentState != null) {
        detailKey.currentState!.refresh();
      }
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

  checkShowDes() async {
    Future<SharedPreferences> _prefs = SharedPreferences.getInstance();
    final SharedPreferences prefs = await _prefs;
    final showDes = prefs.getBool('show_des_hba1c');
    prefs.setBool('show_des_hba1c', false);
    if (showDes == null || showDes) {
      customActionDesKey.currentState!.showDes();
      customTabbarKey.currentState!.showDescription();
    }
  }

  loadDescription() async {
    des = await HbA1CClient().fetchShortGuide(5);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      child: Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: CustomAppBar(
              backgroundColor: R.color.white,
              title: Text(R.string.hba1c.tr(),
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
                      builder: (_) => ActionListPanel(selectedIndex: 0),
                    );
                  },
                  child: Icon(Icons.format_list_bulleted,
                      color: R.color.textDark)),
              actions: [
                CustomActionDescription(
                    key: customActionDesKey,
                    callback: (value) {
                      customTabbarKey.currentState!.showDescription();
                    }),
                IconButton(
                    icon: Icon(Icons.close, color: R.color.black),
                    onPressed: () {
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
                  overviewKey.currentState!.reloadData(periodFilterType);
                  if (detailKey.currentState != null) {
                    detailKey.currentState!.reloadData(periodFilterType);
                  }
                }),
            Expanded(
                child: TabBarView(controller: _tabController, children: [
              HbA1COverviewController(key: overviewKey),
              HbA1CDetailController(key: detailKey)
            ])),
          ]),
          floatingActionButton: FloatingActionButton(
            onPressed: () {
              _showMaterialDialog();
            },
            child:
                Image.asset(R.drawable.ic_button_plus, width: 80, height: 80),
          )),
    );
  }

  _showMaterialDialog() async {
    await showHbA1cInputMethodModal(context);
    // showDialog(
    //   barrierColor: R.color.color0xff003F38.withOpacity(0.8),
    //   useSafeArea: false,
    //   context: context,
    //   builder: (_) => FunkyOverlay(),
    //);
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
    clickTime = valueOfClickTime[ScreenList.HBA1C.index];
    clickTime += 1;

    await AppSettings.setValueOfClickShortGuideIndex(
        ScreenList.HBA1C.index, clickTime);
    if (clickTime > 2 && widget.data != null) {
      Description.showTooltip(context,
          data: widget.data!,
          title: R.string.chi_so_hba1c_doi_voi_benh_tieu_duong.tr());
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
                        R.string.chi_so_hba1c_doi_voi_benh_tieu_duong.tr(),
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
                      GestureDetector(
                          onTap: () => KpiHba1cTracking.clickDetailTab(),
                          child: Tab(text: R.string.detail.tr())),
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
  String name = R.string.mot_nam.tr();
  int selectedIndex = 1;
  @override
  void initState() {
    loadFilter();
    super.initState();
  }

  void loadFilter() async {
    List<String> filters = await AppSettings.getHomeFilters();
    name = filters[ScreenList.HBA1C.index];
    selectedIndex =
        periodIndexOf(name, fallback: defaultPeriodIndex(ScreenList.HBA1C));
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
    // setState(() {
    //   this.isChoose = !isChoose;
    // });
    showModalBottomSheet(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(15))),
        backgroundColor: R.color.white,
        context: context,
        isScrollControlled: true,
        builder: (context) => FillterHbA1C(
            selectedIndex: selectedIndex,
            callback: (value, index) async {
              await AppSettings.setHomeFilters(ScreenList.HBA1C.index, value);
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
