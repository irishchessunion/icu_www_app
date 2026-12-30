class PaymentsController < ApplicationController
  def shop
    @fees = Fee.for_sale
    @has_completed_carts = completed_carts.exists?
    @current_season = Season.new
    @next_season = @current_season.next if Date.today.month == 8
  end

  def cart
    load_cart(:create)
    redirect_to shop_path unless @cart

    if @cart.has_expired_items?
      @cart.refresh_items
    end
  end

  def card
    load_cart
    if @cart.nil? || @cart.items.empty?
      redirect_to shop_path
      return
    end
    if (error = @cart.paid_duplicate_error)
      redirect_to cart_path, alert: error
      return
    end
    if @cart.has_expired_items?
      # Only should occur if the user gets to /card without going through /cart
      flash[:warning] = t("shop.payment.expired_items")
      redirect_to cart_path
      return
    end
    if @cart.total_cost == 0
      render "zero_cost_card"
      return
    end

    @intent = @cart.create_intent
  end

  def charge
    load_cart
    if @cart && !@cart.items.empty?
      @cart.purchase(params, current_user)
      if @cart.paid?
        complete_cart(@cart.id)
        redirect_to confirm_path
      else
        redirect_to cart_path, alert: @cart.last_payment_error_message
      end
    else
      if request.xhr?
        render nothing: true
      else
        redirect_to shop_path
      end
    end
  end

  def confirm
    @cart = last_completed_cart
    redirect_to shop_path unless @cart
  end

  def completed
    carts = completed_carts
    unless current_user.guest?
      @years = carts.distinct.pluck("YEAR(payment_completed)").sort.reverse
      @year = @years.find { |year| year.to_s == params[:year] } || @years.first
      carts = carts.where(payment_completed: Time.zone.local(@year).all_year) if @year
      carts = carts.order(payment_completed: :desc, id: :desc)
    end
    @completed_carts = carts.include_items_plus.to_a
  end

  def new_payment_error
    load_cart
    if @cart.nil? || @cart.items.empty?
      redirect_to shop_path
      return
    end
    @cart.add_payment_error(params[:error], params[:name], params[:email])
    
    if request.xhr?
      render json: nil, status: :ok
    else
      redirect_to shop_path
    end
  end

  private

  def load_cart(option = nil)
    @cart = current_cart(option)
  end
end
