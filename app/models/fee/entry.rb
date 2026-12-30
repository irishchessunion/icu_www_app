class Fee::Entry < Fee
  before_validation :default_attributes

  validates :start_date, :end_date, :sale_start, :sale_end, presence: true
  validates :name, uniqueness: { scope: :start_date, message: "duplicate tournament name and start date" }

  validate :sale_end_date
  validate :sections_subset_of_event

  def sections=(value)
    super(value.is_a?(Array) ? value.compact_blank.join(",") : value)
  end

  def description(full=false)
    parts = []
    parts.push "Entry for" if full
    parts.push name
    parts.push year || years
    parts.join(" ")
  end

  def copy
    fee = self.dup
    fee.name = nil
    fee.amount = nil
    fee.becomes(Fee)
  end

  # Entry fees can't be rolled over: they belong to one event, and new ones are only added from an event's page
  def rolloverable?
    false
  end

  def applies_to?(user)
    return false unless user.player
    return false unless user.player.active?
    return false if Item::Entry.any_duplicates(self, user.player).exists?
    true
  end

  # A player from outside Ireland can be entered as a new player, with this subscription added to the cart
  def new_player_allowed?
    overseas_subscription.present?
  end

  # The on-sale subscription the treasurer marked for overseas entrants, for the event's season
  def overseas_subscription
    return unless event&.subscription_required
    @overseas_subscription ||= Fee::Subscription.on_sale.find_by(overseas: true, years: Season.new(start_date).to_s)
  end

  def rescheduling_error
    if errors.include?(:sale_start)
      "Sale starts on #{sale_start}, after the new sale end (#{sale_end}). Edit the fee first."
    elsif errors.include?(:discount_deadline)
      "No discount deadline fits between #{sale_start} and #{sale_end}. Edit the fee first."
    else
      errors.full_messages.to_sentence
    end
  end

  def self.init_default_attributes(fee)
    if fee.event_id && (event = fee.event)
      fee.start_date = event.start_date
      fee.end_date = event.end_date
      fee.sections ||= event.sections if fee.new_record?
    end

    if fee.start_date.present?
      fee.sale_end = fee.start_date.days_ago(1) if fee.sale_end.blank?
      fee.sale_start = fee.start_date.months_ago(3) if fee.sale_start.blank?
      if fee.end_date.present?
        if fee.start_date.year == fee.end_date.year
          fee.year = fee.start_date.year
          fee.years = nil
        else
          season = Season.new("#{fee.start_date.year} #{fee.end_date.year}")
          fee.years = season.to_s unless season.error
          fee.year = nil
        end
      end
    end

  end

  private

  def default_attributes
    Fee::Entry.init_default_attributes(self)
    adjust_sale_dates if persisted? && event_id && will_save_change_to_start_date?
  end

  def adjust_sale_dates
    return unless sale_end > start_date

    self.sale_end = start_date.yesterday
    return unless discounted_amount && discount_deadline && discount_deadline >= sale_end

    self.discount_deadline = sale_end.yesterday if sale_end.yesterday > sale_start
  end

  def sale_end_date
    if sale_end.present? && start_date.present? && sale_end > start_date
      errors.add(:sale_end, "should end on or before the start date")
    end
  end

  def sections_subset_of_event
    if event
      if event.sections.present?
        unless (section_names - event.section_names).empty?
          errors.add(:sections, "Can only include #{event.sections}")
        end
      elsif sections.present?
        errors.add(:sections, "The event has no sections listed, so you don't need to specify any for the entry fee")
      end
    elsif sections.present?
      errors.add(:sections, "This entry fee is not associated with an event, so you can't specify sections")
    end
  end
end
