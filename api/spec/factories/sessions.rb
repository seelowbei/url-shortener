FactoryBot.define do
  factory :session do
    user
    user_agent { "Mozilla/5.0" }
  end
end
