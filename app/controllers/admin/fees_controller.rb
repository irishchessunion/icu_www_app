class Admin::FeesController < ApplicationController
  before_action :set_fee, only: [:show, :edit, :update, :destroy, :clone, :rollover]
  authorize_resource

  def index
    # Not the nicest method, but accessible_by must be called from Fee::Entry, otherwise an 
    # AssociationError is thrown. Events only have an association with Fee::Entry and not the other types
    if can?(:index, Fee::Entry) && can?(:index, Fee::Subscription) && can?(:index, Fee::Other)
      @fees = Fee.search(params, admin_fees_path)
    else
      @fees = Fee::Entry.accessible_by(current_ability).search(params, admin_fees_path)
    end
    @item_counts = Item.where(fee_id: @fees.matches.map(&:id)).group(:fee_id).count
    save_last_search(@fees, :fees)
  end

  def show
    stuff_for_show
  end

  def new
    @fee = Fee.new
    @fee.type = params[:type] if Fee::TYPES.include?(params[:type])
    if @fee.type == "Fee::Entry"
      # Entry fees can only be added from their event's page
      event = Event.find_by(id: params[:event_id])
      return redirect_to admin_events_path, alert: t("fee.entry.from_event") unless event
      @fee.event_id = event.id
      Fee::Entry.init_default_attributes(@fee)
    end
  end

  def clone
    if @fee.cloneable?
      @fee = @fee.copy
      render "new"
    else
      flash[:alert] = "This fee is can't be cloned"
      redirect_to admin_fee_path(@fee)
    end
  end

  def rollover
    if @fee.rolloverable?
      @fee = @fee.rollover
      render "new"
    else
      flash[:alert] = "This fee can't be rolled over because it would create a duplicate"
      redirect_to admin_fee_path(@fee)
    end
  end

  def create
    @fee = Fee.new(fee_params(:new_record))
    if @fee.is_a?(Fee::Entry) && @fee.event_id.blank?
      redirect_to admin_events_path, alert: t("fee.entry.from_event")
      return
    end
    # authorize_resource only checks the class for create, so check the event this fee is for too
    authorize! :create, @fee

    if @fee.save
      @fee.journal(:create, current_user, request.remote_ip)
      redirect_to admin_fee_path(@fee), notice: "Fee was successfully created"
    else
      flash_first_error(@fee)
      @fee = @fee.becomes(Fee)
      render "new"
    end
  end

  def edit
    @fee = @fee.becomes(Fee)
  end

  def update
    @fee.assign_attributes(fee_params)
    # Stop a fee being moved to an event the user can't manage
    authorize! :update, @fee

    if @fee.save
      @fee.journal(:update, current_user, request.remote_ip)
      redirect_to admin_fee_path(@fee), notice: "Fee was successfully updated"
    else
      flash_first_error(@fee)
      @fee = @fee.becomes(Fee)
      render "edit"
    end
  end

  def destroy
    if @fee.deletable?
      @fee.journal(:destroy, current_user, request.remote_ip)
      @fee.destroy
      redirect_to admin_fees_path, notice: "Fee was successfully deleted"
    else
      flash.now[:alert] = "This fee can't be deleted as it is linked to one or more cart items"
      stuff_for_show
      render "show"
    end
  end

  private

  def set_fee
    @fee = Fee.find(params[:id])
  end

  def fee_params(new_record=false)
    type = new_record ? params[:fee][:type] : @fee.type
    attrs = case type
      when "Fee::Subscription" then %i[years overseas]
      when "Fee::Entry"        then entry_fee_attrs(new_record)
      when "Fee::Other"        then %i[start_date end_date sale_start sale_end discounted_amount discount_deadline min_rating max_rating age_ref_date url days player_required]
      else []
    end
    if attrs.any?
      attrs += %i[name amount min_age max_age active]
      attrs.push(:type) if new_record
    end
    params[:fee].permit(attrs)
  end

  def entry_fee_attrs(new_record)
    attrs = %i[sale_start sale_end discounted_amount discount_deadline min_rating max_rating age_ref_date url organizer_only]
    if new_record
      attrs.push(:event_id)
    elsif @fee.event_id.nil?
      attrs.push(:start_date, :end_date)
    end
    attrs.push(sections: [])
  end

  def stuff_for_show
    @entries = @fee.journal_search if can?(:create, Fee)
    @inputs = @fee.user_inputs
  end
end
