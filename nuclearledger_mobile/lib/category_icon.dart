import 'package:flutter/material.dart';

/// Covers built-in and common imported categories; custom names stay visible.
IconData categoryIcon(String category, {required bool income}) =>
    switch (category.trim()) {
      '餐饮' || '饮食' || '美食' => Icons.restaurant_rounded,
      '交通' || '出行' => Icons.directions_bus_rounded,
      '购物' || '网购' => Icons.shopping_bag_outlined,
      '日用' || '日用品' => Icons.inventory_2_outlined,
      '工资' || '薪资' => Icons.account_balance_wallet_outlined,
      '奖金' => Icons.emoji_events_outlined,
      '住房' || '房租' || '居家' => Icons.home_outlined,
      '娱乐' || '休闲' => Icons.sports_esports_outlined,
      '医疗' || '健康' => Icons.medical_services_outlined,
      '教育' || '学习' => Icons.school_outlined,
      '旅行' || '旅游' => Icons.flight_rounded,
      '运动' => Icons.fitness_center_rounded,
      '通讯' || '话费' => Icons.phone_iphone_rounded,
      '宠物' => Icons.pets_rounded,
      '礼物' || '人情' => Icons.card_giftcard_rounded,
      '水果' => Icons.apple_rounded,
      '零食' => Icons.cookie_outlined,
      '服饰' || '衣服' => Icons.checkroom_rounded,
      '书籍' => Icons.menu_book_outlined,
      '汽车' => Icons.directions_car_outlined,
      '水电' => Icons.bolt_rounded,
      '理财' || '投资' => Icons.show_chart_rounded,
      _ => income ? Icons.south_west_rounded : Icons.sell_outlined,
    };
