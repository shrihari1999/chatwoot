# frozen_string_literal: true

# Platform recipient id for anything sent to the customer on a conversation's
# thread: replies, reactions, typing indicators and seen receipts.
#
# A contact can hold several contact_inboxes on one inbox (a Freshchat-imported
# archive plus the live one), and Contact#get_source_id returns an arbitrary
# one. Use the conversation's own contact_inbox; when that is a Freshchat
# placeholder, which no platform can route to, fall back to the contact's real
# platform id on the same inbox (created by the live webhook handler).
module Messaging::RecipientSourceId
  FRESHCHAT_PLACEHOLDER_PREFIX = 'freshchat-customer-'

  def self.for(conversation)
    source_id = conversation.contact_inbox&.source_id
    return source_id unless source_id&.start_with?(FRESHCHAT_PLACEHOLDER_PREFIX)

    conversation.contact.contact_inboxes
                .where(inbox_id: conversation.inbox_id)
                .where.not('source_id LIKE ?', "#{FRESHCHAT_PLACEHOLDER_PREFIX}%")
                .order(:id)
                .pick(:source_id) || source_id
  end
end
