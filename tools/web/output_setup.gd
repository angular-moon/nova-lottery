extends "res://scripts/output_setup_base.gd"

func open():
	output=app.output
	show()
	display()

func display():
	clear(content)
	brand_header(output.brand,"舞台设置")
	action("完成",1626,41,201,66,dismiss,"primary",25)
	slab(94,189,854,720)
	slab(976,189,852,720)
	caption("舞台输出",156,229,420,60,33,WHITE,true)
	caption("当前输出    /    "+output.label_for(output.mode),157,309,650,42,23,MINT)
	stroke(156,380,728)
	option(Projector.SINGLE,"单屏互动","保留舞台按钮，适合鼠标操作",405)
	option(Projector.CLEAN,"单屏纯净","隐藏按钮，用键盘控制开奖",489)
	caption("按 F8 切换纯净画面，按 F2 返回控制台。",156,590,730,60,22,SUB)
	stroke(156,695,728)
	caption("舞台画质",156,738,115,63,24,WHITE,true)
	var smooth:bool=app.quality.smooth
	action("原画",283,738,116,63,choose_quality.bind(false),"ghost" if smooth else "gold")
	action("流畅",412,738,116,63,choose_quality.bind(true),"gold" if smooth else "ghost")
	caption("流畅模式保留完整动画",554,738,330,63,22,SUB)

	caption("浏览器开奖",1037,229,550,60,33,WHITE,true)
	var saved:bool=app.store.can_write()
	caption("当前浏览器可保存活动" if saved else "存档不可用，请先关闭重复标签页并刷新",1037,309,750,42,23,MINT if saved else RED)
	stroke(1037,380,728)
	for i in 4:
		var title_:String=["准备场次","控制舞台","活动存档","外接投影"][i]
		var hint:String=["请先彩排。仅保留一个标签页，开奖期间保持页面在前台。","空格开始或锁定，方向键切换奖项，H 显示中奖名单。","请使用同一网址和浏览器，清除网站数据前导出明细。","请将浏览器移到投影屏全屏显示。双窗口与手机遥控请用桌面版。"][i]
		caption(title_,1037,402+116*i,670,50,24,WHITE,true)
		caption(hint,1037,450+116*i,743,52,21,SUB)
