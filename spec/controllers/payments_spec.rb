require 'rails_helper'

describe PaymentsController do
  context "no cart exists" do
    it "cart page creates one" do
      expect(Cart.count).to eq 0
      get "cart"
      expect(response).to_not be_redirect
      expect(Cart.count).to eq 1
      cart = Cart.last
      expect(cart.unpaid?).to be true
      expect(session[:cart_id]).to eq cart.id
    end

    it "card page gets a redirect and doesn't set the session" do
      expect(Cart.count).to eq 0
      get "card"
      expect(response).to redirect_to shop_path
      expect(Cart.count).to eq 0
      expect(session[:cart_id]).to be_nil
    end

    it "confirm page gets a redirect and doesn't set the session" do
      expect(Cart.count).to eq 0
      get "confirm"
      expect(response).to redirect_to shop_path
      expect(Cart.count).to eq 0
      expect(session[:cart_id]).to be_nil
    end
  end

  context "a cart exists but not in the session" do
    before(:each) do
      @cart_id = create(:cart).id
    end

    it "cart page creates a new cart" do
      expect(Cart.count).to eq 1
      get "cart"
      expect(response).to_not be_redirect
      expect(Cart.count).to eq 2
      expect(session[:cart_id]).to eq @cart_id + 1
    end

    it "card page gets a redirect and doesn't set the session" do
      expect(Cart.count).to eq 1
      get "card"
      expect(response).to redirect_to shop_path
      expect(Cart.count).to eq 1
      expect(session[:cart_id]).to be_nil
    end

    it "confirm page gets a redirect and doesn't set the session" do
      expect(Cart.count).to eq 1
      get "confirm"
      expect(response).to redirect_to shop_path
      expect(Cart.count).to eq 1
      expect(session[:cart_id]).to be_nil
    end
  end

  context "the current cart is unpaid and empty" do
    before(:each) do
      @cart_id = create(:cart).id
      session[:cart_id] = @cart_id
    end

    it "cart page shows the cart" do
      expect(Cart.count).to eq 1
      get "cart"
      expect(response).to_not be_redirect
      expect(Cart.count).to eq 1
      expect(session[:cart_id]).to eq @cart_id
    end

    it "card page gets a redirect and doesn't alter the session" do
      expect(Cart.count).to eq 1
      get "card"
      expect(response).to redirect_to shop_path
      expect(Cart.count).to eq 1
      expect(session[:cart_id]).to eq @cart_id
    end

    it "confirm page gets a redirect and doesn't alter the session" do
      expect(Cart.count).to eq 1
      get "confirm"
      expect(response).to redirect_to shop_path
      expect(Cart.count).to eq 1
      expect(session[:cart_id]).to eq @cart_id
    end
  end

  context "a paid cart" do
    before(:each) do
      fee = create(:subscription_fee)
      cart = create(:cart,
        status: "paid",
        total: fee.amount,
        original_total: fee.amount,
        payment_method: "stripe",
        payment_ref: "ch_3QMTIr9JTJmjex",
        confirmation_email: "mark@markorr.net",
        payment_name: "DR MARK J L ORR",
        payment_completed: Time.now
      )
      item = create(:paid_subscription_item, fee: fee, cart: cart)
      @cart_id = cart.id
    end

    context "is the current cart" do
      before(:each) do
        session[:cart_id] = @cart_id
      end

      it "cart page clears the session and creates a new empty cart" do
        expect(Cart.count).to eq 1
        get "cart"
        expect(response).to_not be_redirect
        expect(Cart.count).to eq 2
        cart = Cart.last
        expect(cart.unpaid?).to be true
        expect(cart.items.empty?).to be true
        expect(session[:cart_id]).to eq cart.id
      end

      it "card page clears the current cart and gets a redirect" do
        expect(Cart.count).to eq 1
        get "card"
        expect(response).to redirect_to shop_path
        expect(Cart.count).to eq 1
        expect(session[:cart_id]).to eq nil
      end

      it "confirm page gets a redirect but doesn't alter the current cart" do
        expect(Cart.count).to eq 1
        get "confirm"
        expect(response).to redirect_to shop_path
        expect(Cart.count).to eq 1
        expect(session[:cart_id]).to eq @cart_id
      end
    end

    context "is the last completed" do
      before(:each) do
        session[:completed_carts] = [@cart_id]
      end

      it "cart page creates a new empty unpaid cart" do
        expect(Cart.count).to eq 1
        get "cart"
        expect(response).to_not be_redirect
        expect(Cart.count).to eq 2
        cart = Cart.last
        expect(cart.unpaid?).to be true
        expect(cart.items.empty?).to be true
        expect(session[:cart_id]).to eq cart.id
      end

      it "card page gets a redirect and leaves the current cart alone" do
        expect(Cart.count).to eq 1
        get "card"
        expect(response).to redirect_to shop_path
        expect(Cart.count).to eq 1
        expect(session[:cart_id]).to eq nil
      end

      it "confirm page doesn't get a redirect and doesn't alter the current cart" do
        expect(Cart.count).to eq 1
        get "confirm"
        expect(response).to_not be_redirect
        expect(Cart.count).to eq 1
        expect(session[:cart_id]).to eq nil
      end
    end
  end

  context "completed payments" do
    render_views

    let(:user) { create(:user) }
    let(:paid) { { user: user, status: "paid", payment_method: "stripe", payment_completed: "2023-12-31 23:59:59" } }

    it "shows the user's paid online and free checkouts by completion year, newest first" do
      session[:user_id] = user.id
      older = create(:cart, **paid)
      latest = create(:cart, **paid, payment_completed: "2025-02-01")
      free = create(:cart, **paid, payment_method: "free", payment_completed: "2025-01-01")
      create(:cart, **paid, user: create(:user))
      create(:cart, **paid, status: "unpaid")
      create(:cart, **paid, payment_method: "cash", payment_completed: "2024-01-01")
      create(:cart, **paid, payment_method: "cheque")

      get :completed
      expect(response.parsed_body.css("main nav a[href]").map(&:text)).to eq %w[2025 2023]
      expect(assigns(:completed_carts)).to eq [latest, free]

      get :completed, params: { year: "2023" }
      expect(response.parsed_body.css('main nav a[aria-current="page"]').map(&:text)).to eq ["2023"]
      expect(assigns(:completed_carts)).to eq [older]
    end

    it "shows partial and full refunds" do
      session[:user_id] = user.id
      cart = create(:cart, **paid, original_total: 55, total: 55)
      subscription = create(:paid_subscription_item, cart: cart, cost: 35)
      entry = create(:paid_entry_item, cart: cart, cost: 20)

      cart.refund([entry.id], user)
      get :completed
      expect(response.parsed_body.css("main nav a[href]").map(&:text)).to eq ["2023"]
      summary = response.parsed_body.at_css("main tbody")
      items = summary.css("td:first-child").map { |cell| cell.text.squish }
      expect(items).to contain_exactly(subscription.description, "#{entry.description} Refunded")
      expect(summary.text.squish).to include("Subtotal €55.00", "Refund -€20.00", "Total €35.00")

      cart.refund([subscription.id], user)
      get :completed
      expect(response.parsed_body.at_css("main tbody").text.squish).to include("Refund -€55.00", "Total €0.00")
    end

    it "shows guests their session payments without a year menu" do
      cart = create(:cart, status: "paid", payment_method: "stripe", payment_completed: 1.year.ago)
      get :completed, session: { completed_carts: [cart.id] }
      expect(assigns(:completed_carts)).to eq [cart]
      expect(response.parsed_body.at_css(".sub-panel-bar")).to be_nil
    end
  end

  context "a payment that fails our checks, after an earlier completed payment" do
    it "goes back to the cart with an error instead of confirming the earlier payment" do
      earlier = create(:cart, status: "paid", payment_method: "stripe", payment_completed: Time.now)
      cart = create(:cart)
      create(:subscription_item, fee: create(:subscription_fee), cart: cart)
      session[:completed_carts] = [earlier.id]
      session[:cart_id] = cart.id

      post "charge", params: { payment_name: "Mark Orr", confirmation_email: "mark@markorr.net" }

      expect(response).to redirect_to cart_path
      expect(flash[:alert]).to eq "Something went wrong, please contact webmaster@icu.ie"
      expect(cart.reload).to be_unpaid
      expect(session[:completed_carts]).to eq [earlier.id]
    end
  end

  context "the current cart has an item whose discount has expired" do
    let(:cart) { create(:cart) }

    before(:each) do
      session[:cart_id] = cart.id
      allow(Stripe::PaymentIntent).to receive(:create)
    end

    def add_item(discounted_amount)
      fee = create(:entry_fee, amount: 50.0, discounted_amount: discounted_amount, discount_deadline: Date.today.days_ago(1))
      create(:entry_item, fee: fee, cart: cart, cost: discounted_amount)
    end

    it "card page goes back to the cart without creating a payment" do
      add_item(40.0)

      get "card"

      expect(response).to redirect_to cart_path
      expect(flash[:warning]).to eq I18n.t("shop.payment.expired_items")
      expect(Stripe::PaymentIntent).to_not have_received(:create)
    end

    it "card page goes back to the cart even when the discount made the item free" do
      add_item(0.0)

      get "card"

      expect(response).to redirect_to cart_path
      expect(Stripe::PaymentIntent).to_not have_received(:create)
    end
  end

  context "the current cart only has free items" do
    let(:cart) { create(:cart) }

    before(:each) do
      session[:cart_id] = cart.id
      allow(Stripe::PaymentIntent).to receive(:create)
      create(:entry_item, fee: create(:entry_fee, amount: 0.0), cart: cart)
    end

    it "card page shows the zero cost version without creating a payment" do
      get "card"

      expect(response).to render_template("zero_cost_card")
      expect(Stripe::PaymentIntent).to_not have_received(:create)
    end
  end

  context "the current cart is unpaid and has items" do
    let(:player)           { create(:player) }
    let(:subscription_fee) { create(:subscription_fee) }
    let(:entry_fee)        { create(:entry_fee) }
    let(:cart)             { create(:cart) }

    before(:each) do
      session[:cart_id] = cart.id
      allow(Stripe::PaymentIntent).to receive(:create).and_return(double(client_secret: "pi_123_secret_456"))
    end

    it "card page is shown" do
      create(:subscription_item, fee: subscription_fee, player: player, cart: cart)
      create(:entry_item, fee: entry_fee, player: player, cart: cart)

      get "card"

      expect(response).to_not be_redirect
      expect(Stripe::PaymentIntent).to have_received(:create)
    end

    it "card page goes back to the cart if someone else has since paid for the same subscription" do
      create(:subscription_item, fee: subscription_fee, player: player, cart: cart)
      create(:paid_subscription_item, fee: subscription_fee, player: player, cart: create(:cart, status: "paid"))

      get "card"

      expect(response).to redirect_to cart_path
      expect(flash[:alert]).to eq I18n.t("item.error.subscription.already_exists", member: player.name(id: true), season: subscription_fee.years)
      expect(Stripe::PaymentIntent).to_not have_received(:create)
    end

    it "card page goes back to the cart if someone else has since paid for the same entry" do
      create(:entry_item, fee: entry_fee, player: player, cart: cart)
      create(:paid_entry_item, fee: entry_fee, player: player, cart: create(:cart, status: "paid"))

      get "card"

      expect(response).to redirect_to cart_path
      expect(flash[:alert]).to eq I18n.t("item.error.entry.already_entered", member: player.name(id: true))
      expect(Stripe::PaymentIntent).to_not have_received(:create)
    end
  end
end
