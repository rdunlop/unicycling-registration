require 'spec_helper'

describe ExternalResultResultCalculator do
  let(:calc) { described_class.new }

  # has_result? is cached, so it can be true after the result is removed
  describe "when the result is gone but has_result? is still true" do
    let(:competitor) { double(:competitor, has_result?: true, external_result: nil) }

    it { expect(calc.competitor_comparable_result(competitor)).to eq(0) }
    it { expect(calc.competitor_result(competitor)).to be_nil }
  end
end
