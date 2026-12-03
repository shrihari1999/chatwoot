# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Messaging::RecipientSourceId do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account) }
  let(:placeholder) { 'freshchat-customer-6fca1c89-9cc8-4ae3-ac51-827ef16f91c1' }

  def conversation_on(contact_inbox)
    create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
  end

  it "returns the conversation's own source_id" do
    live = create(:contact_inbox, inbox: inbox, contact: contact, source_id: '7079202898853697')

    expect(described_class.for(conversation_on(live))).to eq('7079202898853697')
  end

  # Production shape: the Freshchat archive contact_inbox is older (lower id)
  # than the live one, so Contact#get_source_id returned the placeholder.
  it 'ignores an older Freshchat archive contact_inbox on the same inbox' do
    create(:contact_inbox, inbox: inbox, contact: contact, source_id: placeholder)
    live = create(:contact_inbox, inbox: inbox, contact: contact, source_id: '7079202898853697')

    expect(described_class.for(conversation_on(live))).to eq('7079202898853697')
  end

  it 'falls back to the live source_id when the conversation hangs off the archive' do
    archive = create(:contact_inbox, inbox: inbox, contact: contact, source_id: placeholder)
    create(:contact_inbox, inbox: inbox, contact: contact, source_id: '7079202898853697')

    expect(described_class.for(conversation_on(archive))).to eq('7079202898853697')
  end

  it 'does not pick a live source_id from another inbox' do
    archive = create(:contact_inbox, inbox: inbox, contact: contact, source_id: placeholder)
    create(:contact_inbox, inbox: create(:inbox, account: account), contact: contact, source_id: 'other_inbox_id')

    expect(described_class.for(conversation_on(archive))).to eq(placeholder)
  end
end
