module ItemsHelper
  def item_type_menu(selected, default)
    types = [
      [t(default), ""],
      [t("item.type.subscription"), "Item::Subscription"],
      [t("item.type.entry"), "Item::Entry"],
      [t("item.type.other"), "Item::Other"],
    ]
    options_for_select(types, selected)
  end

  def item_payment_method_menu(selected, default)
    methods = Cart::PAYMENT_METHODS.map { |m| [t("shop.payment.method.#{m}"), m] }
    methods.unshift [t(default), ""]
    options_for_select(methods, selected)
  end

  def item_status_menu(selected, default)
    statuses = Item::STATUSES.map { |s| [t("shop.payment.status.#{s}"), s] }
    statuses.unshift [t("inactive"), "inactive"]
    statuses.unshift [t("active"), "active"]
    statuses.unshift [t(default), ""]
    options_for_select(statuses, selected)
  end

  def item_date_type_menu(selected)
    types = [
      [t("item.date_type.created"), ""],
      [t("item.date_type.paid"), "paid"],
    ]
    options_for_select(types, selected)
  end

  def admin_items_path_for_fee(fee_id)
    admin_items_path(fee_id: fee_id, status: "")
  end

  def item_filter_link(filter, id)
    path = filter == :fee_id ? admin_items_path_for_fee(id) : admin_items_path(filter => id, status: "")
    safe_join(["(", link_to("#{id}↗", path, class: "text-info"), ")"])
  end

  def item_player_link(item)
    player = item.player
    return item.player_name unless player

    safe_join([player.name, content_tag(:small, item_filter_link(:player_id, player.id))], " ")
  end
end
