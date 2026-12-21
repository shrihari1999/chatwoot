require 'rails_helper'

RSpec.describe 'Enterprise Agents API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let!(:custom_role) { create(:custom_role, account: account) }

  let(:settings_manage_role) { create(:custom_role, account: account, permissions: ['settings_manage']) }
  let(:settings_agent) do
    user = create(:user)
    create(:account_user, user: user, account: account, role: :agent, custom_role: settings_manage_role)
    user
  end

  before { account.enable_features!('custom_roles') }

  describe 'POST /api/v1/accounts/{account.id}/agents' do
    let(:params) { { email: 'test@example.com', name: 'Test User', role: 'agent', custom_role_id: custom_role.id } }

    context 'when it is an authenticated administrator' do
      it 'creates an agent with the specified custom role' do
        post "/api/v1/accounts/#{account.id}/agents", headers: admin.create_new_auth_token, params: params, as: :json

        expect(response).to have_http_status(:success)
        agent = account.agents.last
        expect(agent.account_users.first.custom_role_id).to eq(custom_role.id)
        expect(JSON.parse(response.body)['custom_role_id']).to eq(custom_role.id)
      end

      it 'returns not found for a custom role from another account' do
        other_custom_role = create(:custom_role)
        headers = admin.create_new_auth_token

        expect do
          post "/api/v1/accounts/#{account.id}/agents", headers: headers,
                                                        params: params.merge(custom_role_id: other_custom_role.id), as: :json
        end.not_to change(User, :count)

        expect(response).to have_http_status(:not_found)
      end
    end

    context 'when it is an agent with settings_manage permission' do
      it 'creates an agent when role is not administrator' do
        post "/api/v1/accounts/#{account.id}/agents",
             headers: settings_agent.create_new_auth_token,
             params: params,
             as: :json

        expect(response).to have_http_status(:success)
      end

      it 'rejects creating an agent with the administrator role' do
        post "/api/v1/accounts/#{account.id}/agents",
             headers: settings_agent.create_new_auth_token,
             params: params.merge(role: 'administrator'),
             as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe 'PUT /api/v1/accounts/{account.id}/agents/:id' do
    let(:other_agent) { create(:user, account: account, role: :agent) }

    context 'when it is an authenticated administrator' do
      it 'modified the custom role of the agent' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            headers: admin.create_new_auth_token,
            params: { custom_role_id: custom_role.id },
            as: :json

        expect(response).to have_http_status(:success)
        expect(other_agent.account_users.first.reload.custom_role_id).to eq(custom_role.id)
        expect(JSON.parse(response.body)['custom_role_id']).to eq(custom_role.id)
      end

      it 'returns not found for a custom role from another account' do
        other_custom_role = create(:custom_role)

        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            headers: admin.create_new_auth_token,
            params: { custom_role_id: other_custom_role.id },
            as: :json

        expect(response).to have_http_status(:not_found)
        expect(other_agent.account_users.first.reload.custom_role_id).to be_nil
      end

      it 'returns not found for a list of custom role ids without updating the agent' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            headers: admin.create_new_auth_token,
            params: { name: 'Updated Name', custom_role_id: [custom_role.id] },
            as: :json

        expect(response).to have_http_status(:not_found)
        expect(other_agent.reload.name).not_to eq('Updated Name')
      end
    end

    context 'when it is an agent with settings_manage permission' do
      it 'updates the custom role of a non-administrator agent' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            headers: settings_agent.create_new_auth_token,
            params: { custom_role_id: custom_role.id },
            as: :json

        expect(response).to have_http_status(:success)
      end

      it 'rejects updating an administrator target' do
        admin_target = create(:user, account: account, role: :administrator)
        put "/api/v1/accounts/#{account.id}/agents/#{admin_target.id}",
            headers: settings_agent.create_new_auth_token,
            params: { custom_role_id: custom_role.id },
            as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'rejects promoting a non-administrator agent to administrator' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            headers: settings_agent.create_new_auth_token,
            params: { role: 'administrator' },
            as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when the custom_roles feature is disabled' do
      before do
        other_agent.account_users.first.update!(custom_role_id: custom_role.id)
        account.disable_features!('custom_roles')
      end

      it 'ignores assignment but still allows clearing a stale custom role' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            headers: admin.create_new_auth_token, params: { custom_role_id: custom_role.id }, as: :json
        expect(other_agent.account_users.first.reload.custom_role_id).to eq(custom_role.id)

        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            headers: admin.create_new_auth_token, params: { custom_role_id: nil }, as: :json
        expect(other_agent.account_users.first.reload.custom_role_id).to be_nil
      end

      it 'ignores a custom role id from another account' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            headers: admin.create_new_auth_token, params: { custom_role_id: create(:custom_role).id }, as: :json

        expect(response).to have_http_status(:success)
        expect(other_agent.account_users.first.reload.custom_role_id).to eq(custom_role.id)
      end
    end
  end

  describe 'DELETE /api/v1/accounts/{account.id}/agents/:id' do
    context 'when it is an agent with settings_manage permission' do
      it 'rejects deleting an administrator target' do
        admin_target = create(:user, account: account, role: :administrator)
        delete "/api/v1/accounts/#{account.id}/agents/#{admin_target.id}",
               headers: settings_agent.create_new_auth_token,
               as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
