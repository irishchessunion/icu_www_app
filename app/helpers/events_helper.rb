module EventsHelper
  def event_category_menu(selected, default=nil)
    cats = Event::CATEGORIES.map { |cat| [t("event.category.#{cat}"), cat] }
    cats.unshift([t(default), ""]) if default
    options_for_select(cats, selected)
  end

  def event_tournament_type_menu(selected)
    types = Event::TOURNAMENT_TYPES.map { |type| [t("event.tournament_type.#{type}"), type] }
    options_for_select(types, selected)
  end

  def event_month_menu(selected)
    months = (1..12).map { |m| m = "%02d" % m; [t("month.m#{m}"), m] }
    options_for_select(months, selected)
  end

  def event_year_menu(selected)
    years = (2005..Date.today.year + 2).to_a.reverse.map { |y| [y, y] }
    options_for_select(years, selected)
  end

  def event_user_name(user)
    user&.player&.name || t("unknown")
  end

  def event_user_options(users = User.vips.by_name)
    users.filter_map { |user| [user.name, user.id] if user.player }
  end

  def available_event_user_options(event)
    assigned_ids = event.event_users.select(:user_id)
    users = User.organisers.where.not(id: event.user_id).where.not(id: assigned_ids)
    event_user_options(users.by_name)
  end

  def event_owner_filter(selected_id)
    options_for_select(event_user_options.unshift([t("all"), ""]), selected_id)
  end

  def event_owner_menu(event)
    selected_id = event.new_record? ? current_user.id : event.user_id
    users = event_user_options

    # if no user show "select user" option by default
    if selected_id.nil?
      users.unshift([t("event.admin.select_user"), ""])
    elsif users.none? { |_, id| id == selected_id }
      # else:keeps the saved owner id if their account was deleted or roles removed
      users.unshift([event_user_name(event.owner), selected_id])
    end

    options_for_select(users, selected_id.to_s)
  end

  def formatted_event_dates(event)
    start_date = event.start_date
    end_date = event.end_date

    start_day = start_date.day.ordinalize
    end_day = end_date.day.ordinalize

    if start_date == end_date
      # Fri 29th May 2026
      "#{start_date.strftime('%a')} #{start_day} #{start_date.strftime('%B %Y')}"
    elsif start_date.month == end_date.month
      # Fri 29th - Sat 30th May 2026
      "#{start_date.strftime('%a')} #{start_day} - #{end_date.strftime('%a')} #{end_day} #{start_date.strftime('%B %Y')}"
    else
      # "Fri 29th May - Mon 1st June 2026"
      "#{start_date.strftime('%a')} #{start_day} #{start_date.strftime('%B')} - #{end_date.strftime('%a')} #{end_day} #{end_date.strftime('%B %Y')}"
    end
  end

  # ["classical", "rapid"] => "Classical, Rapid"
  def time_controls_as_string(event)
    event.time_controls.map do |control|
      t("event.time_controls.#{control}")
    end.join(", ")
  end

  def event_has_links?(event)
    event.live_games_url.present? ||
      event.live_games_url2.present? ||
      event.report_url.present? ||
      event.streaming_url.present?
  end

  # Parses Lichess broadcast URL, appends the embed string, removes a bg key if present, then appends bg=light key/param.
  def lichess_broadcast_embed_url(url)
    uri = URI.parse(url.sub(%r{\A(https?://(?:www\.)?lichess\.org)/broadcast/}, '\1/embed/broadcast/'))
    query = URI.decode_www_form(uri.query.to_s).reject { |key, _| key == "bg" }
    uri.query = URI.encode_www_form(query << ["bg", "light"])
    uri.to_s
  end

  # @param entry_item [Item::Entry]
  def event_entry_item_description(entry_item)
    desc = ""
    if entry_item.player_id
      if entry_item.player.latest_rating
        desc = "#{entry_item.player.latest_rating} "
      elsif entry_item.player.legacy_rating
        desc = "#{entry_item.player.legacy_rating} "
      end
      desc += "#{entry_item.player.player_title} " if entry_item.player.player_title
      desc += entry_item.player.name
    else
      desc = "Unknown Player"
    end
    desc
  end


  # @param fee_entry [Fee::Entry]
  def event_entry_fee_description(fee_entry)
    descr = fee_entry.name
    extras = []
    if fee_entry.sections.present? && fee_entry.event && fee_entry.event.section_names.size > 1
      extras << "Sections: #{fee_entry.sections}"
    end
    if fee_entry.min_age.present?
      extras << "aged #{fee_entry.min_age} or over"
    end
    if fee_entry.max_age.present?
      extras << "aged #{fee_entry.max_age} or under"
    end

    if fee_entry.min_rating.present?
      extras << "rated >= #{fee_entry.min_rating}"
    end

    if fee_entry.max_rating.present?
      extras << "rated <= #{fee_entry.max_rating}"
    end

    "#{descr} #{extras.join(', ')}"
  end

  # @param fee_entry [Fee::Entry]
  def event_entry_fee_requirements(fee_entry)
    reqs = []
    if fee_entry.min_age.present? && fee_entry.max_age.present?
      reqs << "aged #{fee_entry.min_age}-#{fee_entry.max_age}"
    elsif fee_entry.min_age.present?
      reqs << "aged #{fee_entry.min_age} or over"
    elsif fee_entry.max_age.present?
      reqs << "aged #{fee_entry.max_age} or under"
    end

    if fee_entry.min_rating.present? && fee_entry.max_rating.present?
      reqs << "rated #{fee_entry.min_rating}-#{fee_entry.max_rating}"
    elsif fee_entry.min_rating.present?
      reqs << "rated >= #{fee_entry.min_rating}"
    elsif fee_entry.max_rating.present?
      reqs << "rated <= #{fee_entry.max_rating}"
    end

    reqs.join(', ')
  end

  # Format fee display with optional strikethrough discount styling
  def format_fee_with_discount(fee)
    if fee.discounted?
      content_tag(:span) do
        concat content_tag(:s, euros(fee.amount))
        concat " "
        concat euros(fee.current_amount)
      end
    else
      euros(fee.current_amount)
    end
  end

  # Calculate total amount paid fees for event
  def event_total_paid_fees(event)
    event.fee_entries.sum do |fee|
      fee.items.paid.sum(:cost)
    end
  end

  # Count of total paid entries across all fees
  def event_count_paid_fees(event)
    event.fee_entries.sum { |fee| fee.items.paid.count }
  end

  # Count paid entries for a specific fee
  def fee_paid_entries_count(fee)
    fee.items.paid.count
  end
end
