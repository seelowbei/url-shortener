require "rails_helper"

RSpec.configure do |config|
  config.openapi_root = Rails.root.join("swagger").to_s
  config.openapi_format = :yaml
  config.openapi_strict_schema_validation = true

  config.openapi_specs = {
    "v1/openapi.yaml" => {
      openapi: "3.0.3",
      info: { title: "URL shortener API", version: "v1" },
      servers: [ { url: "/" } ],
      paths: {},
      components: {
        securitySchemes: {
          session_cookie: {
            type: :apiKey, in: :cookie, name: "session_id",
            description: "HttpOnly cookie set by sign-up and login; named __Host-session_id in staging and production"
          }
        },
        schemas: {
          Error: {
            type: :object,
            required: %w[error],
            properties: {
              error: {
                type: :object,
                required: %w[code message fields],
                properties: {
                  code: { type: :string, description: "Stable machine-readable code" },
                  message: { type: :string },
                  fields: {
                    type: :object,
                    nullable: true,
                    description: "Validation messages per request field",
                    additionalProperties: { type: :array, items: { type: :string } }
                  }
                }
              }
            }
          },
          Link: {
            type: :object,
            required: %w[code short_url destination_url custom_alias clicks_count analytics_enabled status created_at expires_at],
            properties: {
              code: { type: :string, example: "aZ3kP9q" },
              short_url: { type: :string, format: :uri, example: "https://go.cellow.space/aZ3kP9q" },
              destination_url: { type: :string, format: :uri, example: "https://example.com/a/long/path" },
              custom_alias: { type: :boolean },
              clicks_count: { type: :integer, minimum: 0 },
              analytics_enabled: {
                type: :boolean,
                description: "Whether clicks are tracked; always false for an anonymous link"
              },
              status: {
                type: :string,
                enum: %w[active disabled flagged],
                description: "disabled wins over flagged: a disabled link answers 404 either way"
              },
              created_at: { type: :string, format: "date-time" },
              expires_at: {
                type: :string, format: "date-time", nullable: true,
                description: "When an anonymous link stops working and is deleted; null for an account's link"
              }
            }
          },
          LinkPage: {
            type: :object,
            required: %w[data meta summary],
            properties: {
              data: { type: :array, items: { "$ref" => "#/components/schemas/Link" } },
              meta: { "$ref" => "#/components/schemas/PageMeta" },
              summary: { "$ref" => "#/components/schemas/LinkSummary" }
            }
          },
          LinkSummary: {
            type: :object,
            required: %w[clicks active],
            description: "Totals over all of the user's live links, not just this page",
            properties: {
              clicks: { type: :integer, minimum: 0, description: "Sum of clicks_count" },
              active: { type: :integer, minimum: 0, description: "Links that are neither disabled nor flagged" }
            }
          },
          LinkCreate: {
            type: :object,
            required: %w[link],
            properties: {
              link: {
                type: :object,
                required: %w[url],
                properties: {
                  url: { type: :string, maxLength: 2048, example: "https://example.com/a/long/path" },
                  alias: {
                    type: :string,
                    pattern: "^[A-Za-z0-9_-]{3,30}$",
                    description: "Optional custom code: unique (case-sensitive) and not a reserved word in any case"
                  },
                  analytics_enabled: {
                    type: :boolean,
                    description: "Track clicks on the link; defaults to false and is ignored without a session"
                  }
                }
              }
            }
          },
          PageMeta: {
            type: :object,
            required: %w[page pages count],
            properties: {
              page: { type: :integer, minimum: 1, description: "The requested page; past the last one, data is empty" },
              pages: { type: :integer, minimum: 1 },
              count: { type: :integer, minimum: 0, description: "Total records across all pages" }
            }
          },
          LinkUpdate: {
            type: :object,
            required: %w[link],
            properties: {
              link: {
                type: :object,
                description: "Send any of the keys; the others keep their values",
                properties: {
                  destination_url: { type: :string, maxLength: 2048, example: "https://example.com/another/path" },
                  disabled: { type: :boolean, description: "A disabled link answers 404 until enabled again" },
                  analytics_enabled: { type: :boolean, description: "Track clicks from now on" }
                }
              }
            }
          },
          LinkStats: {
            type: :object,
            required: %w[range total_clicks unique_visitors timeseries referrers countries devices browsers],
            description: "Clicks in the range, from PostHog; cached for 60 seconds per link and range",
            properties: {
              range: { type: :string, enum: %w[7d 30d 90d] },
              total_clicks: { type: :integer, minimum: 0 },
              unique_visitors: { type: :integer, minimum: 0, description: "Approximate: visitor hashes change daily" },
              timeseries: {
                type: :array,
                description: "One entry per UTC day of the range, oldest first, today last",
                items: {
                  type: :object,
                  required: %w[date clicks],
                  properties: { date: { type: :string, format: :date }, clicks: { type: :integer, minimum: 0 } }
                }
              },
              referrers: {
                type: :array,
                description: "Top 10 referring domains; $direct when there was no usable referrer",
                items: {
                  type: :object,
                  required: %w[domain clicks],
                  properties: { domain: { type: :string, example: "t.co" }, clicks: { type: :integer, minimum: 0 } }
                }
              },
              countries: {
                type: :array,
                description: "Top 10 countries; code is null when GeoIP found none",
                items: {
                  type: :object,
                  required: %w[code clicks],
                  properties: {
                    code: { type: :string, nullable: true, example: "SG", description: "ISO 3166-1 alpha-2" },
                    clicks: { type: :integer, minimum: 0 }
                  }
                }
              },
              devices: {
                type: :array,
                items: {
                  type: :object,
                  required: %w[type clicks],
                  properties: { type: { type: :string, example: "Mobile" }, clicks: { type: :integer, minimum: 0 } }
                }
              },
              browsers: {
                type: :array,
                description: "Top 10",
                items: {
                  type: :object,
                  required: %w[name clicks],
                  properties: { name: { type: :string, example: "Chrome" }, clicks: { type: :integer, minimum: 0 } }
                }
              }
            }
          },
          User: {
            type: :object,
            required: %w[email has_password tracked_links_limit],
            properties: {
              email: { type: :string, format: :email, example: "user@example.com" },
              tracked_links_limit: {
                type: :integer, nullable: true, example: 3,
                description: "How many live links may have analytics on at once; null when unlimited"
              },
              has_password: {
                type: :boolean,
                description: "False for an account that only signs in with Google; it confirms with Google instead"
              }
            }
          },
          UserCreate: {
            type: :object,
            required: %w[user],
            properties: {
              user: {
                type: :object,
                required: %w[email password],
                properties: {
                  email: { type: :string, format: :email, maxLength: 254, example: "user@example.com" },
                  password: { type: :string, format: :password, minLength: 12, description: "At most 72 bytes" }
                }
              }
            }
          },
          AccountDelete: {
            type: :object,
            required: %w[account],
            properties: {
              account: {
                type: :object,
                properties: {
                  password: {
                    type: :string, format: :password, description: "The current password, when has_password is true"
                  },
                  google_credential: {
                    type: :string,
                    description: "A Google ID token for the account's Google login, when has_password is false"
                  }
                }
              }
            }
          },
          PasswordChange: {
            type: :object,
            required: %w[password_change],
            properties: {
              password_change: {
                type: :object,
                required: %w[current_password password],
                properties: {
                  current_password: { type: :string, format: :password },
                  password: { type: :string, format: :password, minLength: 12, description: "At most 72 bytes" }
                }
              }
            }
          },
          SessionCreate: {
            type: :object,
            required: %w[session],
            properties: {
              session: {
                type: :object,
                required: %w[email password],
                properties: {
                  email: { type: :string, example: "user@example.com" },
                  password: { type: :string, format: :password }
                }
              }
            }
          },
          GoogleSession: {
            type: :object,
            required: %w[email has_password tracked_links_limit password_removed],
            properties: {
              email: { type: :string, format: :email, example: "user@example.com" },
              has_password: { type: :boolean },
              tracked_links_limit: {
                type: :integer, nullable: true, example: 3,
                description: "How many live links may have analytics on at once; null when unlimited"
              },
              password_removed: {
                type: :boolean,
                description: "True only when this login linked Google to an account and removed its password"
              }
            }
          },
          GoogleSessionCreate: {
            type: :object,
            required: %w[google],
            properties: {
              google: {
                type: :object,
                required: %w[credential],
                properties: {
                  credential: { type: :string, description: "The ID token from Google Identity Services" },
                  legal_accepted: { type: :boolean, description: "True when the page showed the terms and privacy notice (the sign-up page); only then is the agreement recorded" }
                }
              }
            }
          },
          PasswordResetCreate: {
            type: :object,
            required: %w[password_reset],
            properties: {
              password_reset: {
                type: :object,
                required: %w[email],
                properties: {
                  email: { type: :string, example: "user@example.com" }
                }
              }
            }
          },
          PasswordResetUpdate: {
            type: :object,
            required: %w[password_reset],
            properties: {
              password_reset: {
                type: :object,
                required: %w[token password],
                properties: {
                  token: { type: :string, description: "From the emailed link's #token= fragment; valid for 15 minutes" },
                  password: { type: :string, format: :password, minLength: 12, description: "At most 72 bytes" }
                }
              }
            }
          }
        }
      }
    }
  }
end
