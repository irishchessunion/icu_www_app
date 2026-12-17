require 'rails_helper'

describe Fee do
  include_context "features"

  it "links each fee's item count to its items, including zero counts" do
    login "treasurer"
    fee = create(:entry_fee)
    create_list(:entry_item, 2, fee: fee)
    empty_fee = create(:subscription_fee)

    visit admin_fees_path
    expect(page).to have_link("0 items", href: admin_items_path(fee_id: empty_fee.id, status: ""))
    click_link "2 items", href: admin_items_path(fee_id: fee.id, status: "")
    expect(page).to have_css("td", text: fee.description, count: 2)
  end

  context "authorization" do
    let(:fee)    { create(:subscription_fee) }
    let(:level1) { %w[admin treasurer] }
    let(:level2) { User::ROLES.reject { |role| level1.include?(role) || role == 'organiser' }.append("guest") }
    let(:paths)  { [admin_fees_path, admin_fee_path(fee), edit_admin_fee_path(fee), new_admin_fee_path, clone_admin_fee_path(fee), rollover_admin_fee_path(fee)] }

    it "level 1 can manage subscription fees" do
      level1.each do |role|
        login role
        paths.each do |path|
          visit path
          expect(page).to_not have_css(failure)
        end
      end
    end

    it "level 2 have no access" do
      level2.each do |role|
        login role
        paths.each do |path|
          visit path
          expect(page).to have_css(failure, text: unauthorized)
        end
      end
    end
  end
end
