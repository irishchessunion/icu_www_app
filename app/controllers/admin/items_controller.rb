class Admin::ItemsController < ApplicationController
  before_action :set_item, only: [:edit, :update]
  authorize_resource only: [:edit, :update]

  def index
    authorize! :index, Item
    params[:format] = 'csv' if generating_csv?
    @params = params.permit(:description, :type, :status, :payment_method, :player_id, :first_name, :last_name, :date_type, :from_date, :to_date,
                            :format, :commit, :fee_id, :event_id)

    fee = Fee.find_by(id: params[:fee_id]) if params[:fee_id].present?
    @report_name = params[:description].presence || fee&.description(:full)

    if params[:event_id].present?
      event = Event.find_by(id: params[:event_id])
      @title = I18n.t("item.items_for_event", event: event&.name || I18n.t("item.event_not_found"))
    elsif params[:fee_id].present?
      @title = I18n.t("item.items_for_fee", fee: fee&.name || I18n.t("item.fee_not_found"))
    else
      @title = I18n.t("item.items")
    end

    # A hash condition is used in ability.rb due to accessible_by not working with the nested joins
    # This is ugly but it prevents an AssocationError
    if can?(:index, Item::Entry) && can?(:index, Item::Subscription) && can?(:index, Item::Other)
      @items = Item.search(params, admin_items_path)
    else
      @items = Item::Entry.accessible_by(current_ability).search(params, admin_items_path)
    end

    flash.now[:warning] = t("no_matches") if @items.count == 0

    filename = (@report_name || @title).tr(" ", "_")
    respond_to do |format|
      format.html do
        if generating_csv?
          send_data csv_data, filename: "#{filename}.csv", type: 'text/csv'
        else
          render :index
        end
      end
      format.csv do
        send_data csv_data, filename: "#{filename}.csv", type: 'text/csv'
      end
      format.txt do
        send_data txt_data, filename: "#{filename}.txt", type: 'text/txt'
      end
    end
  end  
  
  def sales_ledger
    authorize! :sales_ledger, Item
    @ledger = SalesLedger.new
  end

  def edit
    @fee = @item.fee
    @player_name = @item.player.name(id: true) if @item.player
  end

  def update
    unless @item.is_a?(Item::Entry) && @item.movable_sections.include?(item_params[:section])
      redirect_to edit_admin_item_path(@item), alert: t("item.move.invalid_section")
      return
    end
    @item.update(item_params)
    redirect_to event_path(@item.fee.event_id) if @item.fee.event_id
  end

  private

  def set_item
    @item = Item.find(params[:id])
  end

  private

  def generating_csv?
    params[:commit] == "Generate CSV"
  end

  def item_params
    params.require(:item).permit(:section)
  end

  def csv_data
    generator = Admin::EntryListCsvGenerator.new
    generator.generate_from_items(@items.includes(fee: :event), @report_name, can?(:show, Cart), show_paid_date: true)
  end

  def txt_data
    generator = Admin::SwissManagerGenerator.new
    generator.generate_from_items(@items.matches.where(type: Item::Entry.name).paid)
  end
end
