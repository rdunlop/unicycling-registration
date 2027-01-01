require 'spec_helper'

# Checks the positions kept by acts_as_list. Positions are changed the same way
# as SortableObject#update_row_order does it: assign the position, then save.
describe "List ordering" do
  def move(record, position)
    record.reload.position = position
    record.save!
  end

  describe "a list without a scope (Category)" do
    let!(:first) { FactoryBot.create(:category, name: "first") }
    let!(:second) { FactoryBot.create(:category, name: "second") }
    let!(:third) { FactoryBot.create(:category, name: "third") }

    def list
      Category.reorder(:position).map { |category| [category.name, category.position] }
    end

    it "adds new items to the bottom" do
      expect(list).to eq([["first", 1], ["second", 2], ["third", 3]])
    end

    it "inserts a new item at a given position" do
      FactoryBot.create(:category, name: "new", position: 2)

      expect(list).to eq([["first", 1], ["new", 2], ["second", 3], ["third", 4]])
    end

    it "moves an item down" do
      move(first, 3)

      expect(list).to eq([["second", 1], ["third", 2], ["first", 3]])
    end

    it "moves an item up" do
      move(third, 1)

      expect(list).to eq([["third", 1], ["first", 2], ["second", 3]])
    end

    it "closes the gap when an item is deleted" do
      second.reload.destroy!

      expect(list).to eq([["first", 1], ["third", 2]])
    end
  end

  describe "a list with a scope (EventCategory, per event)" do
    let(:event) { FactoryBot.create(:event) }
    let(:other_event) { FactoryBot.create(:event) }
    # Every event starts with an "All" category at position 1
    let!(:all) { event.event_categories.first }
    let!(:second) { FactoryBot.create(:event_category, event: event, name: "second") }
    let!(:third) { FactoryBot.create(:event_category, event: event, name: "third") }
    let!(:other) { FactoryBot.create(:event_category, event: other_event, name: "other") }

    def list(for_event = event)
      EventCategory.where(event: for_event).order(:position).map { |category| [category.name, category.position] }
    end

    def expect_other_list_unchanged
      expect(list(other_event)).to eq([["All", 1], ["other", 2]])
    end

    it "adds new items to the bottom of their own list" do
      expect(list).to eq([["All", 1], ["second", 2], ["third", 3]])
      expect_other_list_unchanged
    end

    it "inserts a new item at a given position" do
      FactoryBot.create(:event_category, event: event, name: "new", position: 2)

      expect(list).to eq([["All", 1], ["new", 2], ["second", 3], ["third", 4]])
      expect_other_list_unchanged
    end

    it "moves an item down" do
      move(all, 3)

      expect(list).to eq([["second", 1], ["third", 2], ["All", 3]])
      expect_other_list_unchanged
    end

    it "moves an item up" do
      move(third, 1)

      expect(list).to eq([["third", 1], ["All", 2], ["second", 3]])
      expect_other_list_unchanged
    end

    it "closes the gap when an item is deleted" do
      second.reload.destroy!

      expect(list).to eq([["All", 1], ["third", 2]])
      expect_other_list_unchanged
    end

    it "moves an item to the bottom of another list and closes the gap" do
      second.reload.update!(event: other_event)

      expect(list).to eq([["All", 1], ["third", 2]])
      expect(list(other_event)).to eq([["All", 1], ["other", 2], ["second", 3]])
    end
  end
end
