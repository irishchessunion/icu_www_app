class Event < ApplicationRecord
  include Expandable
  include Geocodable
  include Journalable
  include Normalizable
  include Pageable
  include Remarkable
  include WysiwygEditable

  journalize %w[flyer_file_name flyer_content_type flyer_file_size name location lat long start_date end_date time_controls is_fide_rated
              active category contact email phone url pairings_url results_url report_url live_games_url live_games_url2 prize_fund note
              sections subscription_required streaming_url tournament_type time_control_details icu_rated max_participants], "/events/%d"

  MIN_SIZE = 1.kilobyte
  MAX_SIZE = 3.megabytes
  CATEGORIES = %w[irish junior women foreign junint]
  TIME_CONTROLS = %w[classical rapid blitz].freeze
  TOURNAMENT_TYPES = %w[swiss round_robin knockout].freeze
  # Events lasting up to this many days (counting the first and last) are short, so they show in the homepage event lists
  MAX_SHORT_EVENT_DAYS = 13
  EDIT_AFTER_STARTED = %w[name end_date location lat long
                         time_controls category sections short_event is_fide_rated prize_fund flyer contact email phone
                         url pairings_url live_games_url live_games_url2 streaming_url results_url report_url note markdown
                         tournament_type time_control_details icu_rated max_participants].freeze
  EDIT_AFTER_ENDED = %w[url pairings_url live_games_url live_games_url2 streaming_url results_url report_url note markdown].freeze
  TYPES = {
    pdf:  "application/pdf",
    doc:  "application/msword",
    docx: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    rtf:  ["application/rtf", "text/rtf"],
  }
  EXTENSIONS = /\.(#{TYPES.values.join("|")})\z/i
  CONTENT_TYPES = TYPES.values.flatten


  scope :active, -> { where(active: true) }
  scope :short, -> { where(short_event: true) }
  scope :is_fide_rated, -> { where(is_fide_rated: true) }
  scope :with_geocodes, -> { where.not(lat: nil).where.not(long: nil) }
  scope :upcoming, -> { where("start_date > ?", Date.today).order(:start_date) }

  scope :classical, -> { where("JSON_CONTAINS(time_controls, ?)", '"classical"') }
  scope :rapid, -> { where("JSON_CONTAINS(time_controls, ?)", '"rapid"') }
  scope :blitz, -> { where("JSON_CONTAINS(time_controls, ?)", '"blitz"') }

  scope :junior, -> { where(category: "junior") }
  scope :junint, -> { where(category: "junint") }
  scope :wint, -> { where(category: "wint") }
  scope :women, -> { where(category: "women") }
  has_attached_file :flyer, keep_old_files: true

  belongs_to :user
  has_many :event_users, dependent: :destroy
  has_many :event_organisers, through: :event_users, source: :user
  has_many :fee_entries, class_name: 'Fee::Entry'
  attribute :time_controls, :json, default: -> { ["classical"] }

  before_validation :ensure_time_controls_is_array
  before_validation :normalize_attributes
  before_validation :set_short_event
  before_update :sync_entry_fee_dates, if: :dates_changing?

  wysiwyg_editable :note, required: false, filter_html: true

  validates_attachment :flyer, content_type: { file_name: EXTENSIONS, content_type: CONTENT_TYPES }, size: { in: MIN_SIZE..MAX_SIZE }
  validates :name, presence: true, length: { maximum: 75 }
  validates :location, presence: true, length: { maximum: 100 }
  validates :source, inclusion: { in: Global::SOURCES }
  validates :email, email: true, allow_nil: true
  validates :category, inclusion: { in: CATEGORIES }
  validates :user_id, numericality: { integer_only: true, greater_than: 0 }
  validates :lat,  numericality: { greater_than_or_equal_to: -80.0, less_than_or_equal_to: 80.0, message: "must be between ±80.0" }, allow_nil: true
  validates :long, numericality: { greater_than_or_equal_to: -180.0, less_than_or_equal_to: 180.0, message: "must be between ±180.0" }, allow_nil: true
  validates :prize_fund, numericality: { greater_than: 0.0 }, allow_nil: true
  validates :tournament_type, inclusion: { in: TOURNAMENT_TYPES }
  validates :time_control_details, length: { maximum: 50 }
  validates :max_participants, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :start_date, :end_date, presence: true
  validates :url, url: true, allow_blank: true
  validates :pairings_url, url: true, allow_blank: true
  validates :live_games_url, url: true, allow_blank: true
  validates :live_games_url2, url: true, allow_blank: true
  validates :results_url, url: true, allow_blank: true
  validates :report_url, url: true, allow_blank: true
  validates :streaming_url, url: true, allow_blank: true
  validates :start_date, date: { on_or_after: :today }, on: :create, unless: Proc.new { |e| e.source == "www1" }
  validates :end_date, date: { on_or_after: :today }, on: :create, unless: Proc.new { |e| e.source == "www1" }

  validate :valid_dates
  validate :restrict_edits_if_started, on: :update
  validate :restrict_edits_if_ended, on: :update
  validate :time_controls_must_be_valid
  validate :note_expansions
  validate :valid_entry_fee_dates, on: :update, if: :dates_changing?

  scope :include_player, -> { includes(user: :player) }
  scope :ordered, -> { order(:start_date, :end_date, :name) }
  scope :past, -> { where("end_date < ?", Date.today).order(end_date: :desc) }
  scope :active, -> { where(active: true) }

  def self.search(params, path)
    matches = ordered.include_player

    # include inactive?
    matches = matches.where(active: true) unless params[:include_inactive] == "on"
    matches = matches.where(is_fide_rated: true) if params[:is_fide_rated] == "on"

    # search
    if params[:search].present?
      matches = matches.where("name LIKE :term OR location LIKE :term", term: "%#{params[:search]}%")
    end

    # from date
    default = Date.today
    params[:year] = default.year.to_s unless params[:year].to_s.match(/\A20\d\d\z/)
    params[:month] = "%02d" % default.month unless params[:month].to_s.match(/\A(0[1-9]|1[0-2])\z/)
    day = (default.year.to_s == params[:year] && default.strftime("%m") == params[:month]) ? default.strftime("%d") : "01"
    matches = matches.where("start_date >= ?", "#{params[:year]}-#{params[:month]}-#{day}")

    # category
    category_values = {
      "all" => CATEGORIES,
      "women" => ["women"],
      "juniors" => ["junior", "junint"],
      "international" => ["foreign", "junint"]
    }
    matches = matches.where(category: category_values[params[:category]] || CATEGORIES)

    # time control
    if TIME_CONTROLS.include?(params[:time_controls])
      matches = matches.where(
        "JSON_CONTAINS(time_controls, ?)",
        params[:time_controls].to_json
      )
    end

    paginate(matches, params, path)
  end

  def self.admin_search(params, path, user)
    matches = includes(:user)

    # organisers see only their own events & events they have been added to
    unless user.admin?
      matches = matches.includes(:event_users)
      matches = matches.where("events.user_id = ? OR EXISTS (SELECT 1 FROM event_users WHERE event_users.event_id = events.id AND event_users.user_id = ?)", user.id, user.id)
    end

    # filter by specific user (admin-only)
    if user.admin? && params[:user_id].present?
      matches = matches.where(user_id: params[:user_id])
    end

    # event name
    if params[:name].present?
      matches = matches.where("name LIKE ?", "%#{params[:name]}%")
    end

    # return all upcoming events and paginated past events
    {
      upcoming: matches.upcoming,
      past: paginate(matches.past, params, path)
    }
  end


  # EventUser helpers
  def owner
    user
  end

  def owner?(user)
    self.user_id == user.id
  end

  def has_full_access?(user)
    return true if owner?(user)
    event_users.exists?(user_id: user.id, role: "full_access")
  end

  def has_limited_access?(user)
    event_users.exists?(user_id: user.id, role: "limited_access")
  end

  def has_any_access?(user)
    return true if owner?(user)
    event_users.exists?(user_id: user.id)
  end


  # @return [Array<Item::Entry>] belonging to this event
  def items
    # should be safe since ID is not a user entered value and using the normal syntax throws errors
    Item::Entry.joins(:fee).joins(:player).preload(:player, :cart).where("fees.event_id=?", id).order(Arel.sql("coalesce(players.latest_rating, players.legacy_rating) desc"))
  end

  # @return [Array<String>] A collection of section names for this event. Mostly "Minor", "Intermediate", "Major", "Masters"
  def section_names
    (sections || '').split(',').map {|s| s.strip}
  end

  # The active entry fees that apply to each section. An event without sections has one, called "all", with every fee.
  # As on the event page, a fee with no sections of its own isn't listed under any of the event's sections.
  # @return [Hash{String => Array<Fee::Entry>}]
  def fees_by_section
    fees = fee_entries.select(&:active).sort_by { |f| [f.name.to_s, f.id] }
    return { "all" => fees } if section_names.empty?
    section_names.index_with { |name| fees.select { |f| f.section_names.include?(name) } }
  end

  # @return [Date, nil] the last day any of the active entry fees is on sale
  def registration_deadline
    fee_entries.select(&:active).filter_map(&:sale_end).max
  end

  def expand(opt)
    %q{<a href="/events/%d">%s</a>} % [id, opt[:name] || opt[:title] || name]
  end

  def dates
    parts = []
    if start_date.year == end_date.year
      unless start_date.year == Date.today.year
        parts.unshift start_date.year
      end
      if start_date.month == end_date.month
        parts.unshift I18n.t("month.s#{start_date.strftime('%m')}")
        if start_date.mday == end_date.mday
          parts.unshift start_date.mday
        else
          parts.unshift "#{start_date.mday}–#{end_date.mday}"
        end
      else
        parts.unshift I18n.t("month.s#{end_date.strftime('%m')}")
        parts.unshift "#{end_date.mday}"
        parts.unshift "–"
        parts.unshift I18n.t("month.s#{start_date.strftime('%m')}")
        parts.unshift "#{start_date.mday}"
      end
    else
      parts.unshift end_date.year
      parts.unshift I18n.t("month.s#{end_date.strftime('%m')}")
      parts.unshift "#{end_date.mday}"
      parts.unshift "–"
      parts.unshift start_date.year
      parts.unshift I18n.t("month.s#{start_date.strftime('%m')}")
      parts.unshift "#{start_date.mday}"
    end
    parts.join(" ")
  end

  # @return [Array<String>] Example: ["30 Dec 2025", "–", "2 Jan 2026"]
  # Purpose is that we can line-wrap after each span if required on smaller screens
  def multiyear_dates_as_spans
    start_str = [
      start_date.mday,
      I18n.t("month.s#{start_date.strftime('%m')}"),
      start_date.year
    ].join(" ")

    end_str = [
      end_date.mday,
      I18n.t("month.s#{end_date.strftime('%m')}"),
      end_date.year
    ].join(" ")

    [start_str, "–", end_str]
  end

  def geocodes?
    active && lat.present? && long.present?
  end

  def map_marker_key
    return 'other' if time_controls.blank?

    time_controls.map(&:to_s).join('_')
  end

  private

  def normalize_attributes
    normalize_blanks(:contact, :phone, :email, :url, :note, :time_control_details)
  end

  # For old records with NULL value for time_controls
  def ensure_time_controls_is_array
    self.time_controls ||= []
  end

  def valid_dates
    if start_date.present? && end_date.present?
      if start_date > end_date
        errors.add(:start_date, "can't start after it ends")
      elsif end_date.year > start_date.year + 1
        errors.add(:end_date, "must end in the same or next year it starts")
      end
    end
  end

  def set_short_event
    return if start_date.blank? || end_date.blank?
    self.short_event = (end_date - start_date).to_i + 1 <= MAX_SHORT_EVENT_DAYS
  end

  def dates_changing?
    will_save_change_to_start_date? || will_save_change_to_end_date?
  end

  def valid_entry_fee_dates
    return if errors.any?

    # Validate fresh records so proposed dates don't change the cached fees.
    fee_entries.all.each do |fee|
      errors.add(:base, "#{fee.name}: #{fee.rescheduling_error}") unless fee.valid?
    end
  end

  def sync_entry_fee_dates
    fee_entries.reload.each(&:save!)
  end

  def restrict_edits_if_started
    return if start_date.blank?
    return if start_date > Date.today

    disallowed_changes = changed - EDIT_AFTER_STARTED
    if disallowed_changes.any?
      errors.add(:start_date, "Trying to change a field that can no longer by edited as event has started")
    end
  end

  def restrict_edits_if_ended
    return if end_date.blank?
    return if end_date >= Date.today

    disallowed_changes = changed - EDIT_AFTER_ENDED
    if disallowed_changes.any?
      errors.add(:end_date, "Trying to change a field that can no longer by edited as event has ended")
    end
  end

  def note_expansions
    return unless note.present?
    errors.add(:note, "can't include images") if note.include?("[IMG:")
    expand_all(note, true)
  rescue => e
    errors.add(:note, e.message)
  end

  def time_controls_must_be_valid
    return if time_controls.blank?

    invalid_values = time_controls - TIME_CONTROLS
    errors.add(:time_controls, "contains invalid values: #{invalid_values.join(', ')}") if invalid_values.any?
  end
end
