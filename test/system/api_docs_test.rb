require "application_system_test_case"

class ApiDocsTest < ApplicationSystemTestCase
  test "Swagger UI renders the spec with no external resource" do
    visit api_v1_docs_path

    assert_selector ".opblock-summary-path", text: "/projects", match: :first
    external = page.evaluate_script("performance.getEntriesByType('resource').map(e => e.name).filter(url => !url.startsWith(location.origin) && !url.startsWith('data:'))")
    assert_empty external
  end
end
