@api
Feature: Authorization

  Background:
    * call read('classpath:common/reset.feature')
    * url baseUrl
    * path '/v1/transactions'
    * def schema = read('classpath:common/transaction-schema.json')

  Scenario: Check that an approved purchase matches the response contract
    Given request txn()
    When method post
    Then status 201
    And match response == schema
    And match response contains { status: 'APPROVED', response_code: '00', host_id: 'host-a', duplicate: false }
    And match response.pan_masked == '411111******1111'
    And match response.attempts == [{ host: 'host-a', result: '00' }]

  Scenario: Check that the full PAN never appears in a response
    Given request txn()
    When method post
    Then status 201
    And match karate.toString(response) !contains '4111111111111111'

  Scenario Outline: Check that card <pan> is routed by its BIN to <host>
    Given request txn({ pan: '<pan>' })
    When method post
    Then status 201
    And match response.host_id == '<host>'

    Examples:
      | pan                 | host   |
      | 4111111111111111    | host-a |
      | 5555555555554444    | host-b |
      | 2223000048400011    | host-b |
      | 5061000000000000007 | host-d |

  Scenario Outline: Check that a purchase of <amount> gets response code <code>
    Given request txn({ amount: <amount> })
    When method post
    Then status 201
    And match response.response_code == '<code>'
    And match response.status == '<status>'
    And match response == schema

    Examples:
      | amount | code | status   |
      | 10000  | 00   | APPROVED |
      | 10005  | 05   | DECLINED |
      | 10051  | 51   | DECLINED |
      | 10061  | 61   | DECLINED |
      | 10091  | 91   | DECLINED |

  Scenario: Check that a refund with a decline test amount is still approved
    Given request txn({ type: 'refund', amount: 10051 })
    When method post
    Then status 201
    And match response.response_code == '00'

  Scenario: Check that an expired card is declined by the issuer with 54
    Given request txn({ expiry: '2001' })
    When method post
    Then match response contains { response_code: '54', response_message: 'Expired card' }

  Scenario: Check that a PAN failing the Luhn check is declined by the switch without contacting a host
    Given request txn({ pan: '4111111111111112' })
    When method post
    Then match response contains { response_code: '14', host_id: null, attempts: [] }

  Scenario: Check that an unrouted BIN is declined with 92
    Given request txn({ pan: '6011000990139424' })
    When method post
    Then match response.response_code == '92'

  Scenario: Check that a repeated terminal and STAN returns the original result as a duplicate
    * def body = txn()
    Given request body
    When method post
    Then status 201
    * def original = response

    Given path '/v1/transactions'
    And request karate.merge(body, { amount: 99999 })
    When method post
    Then status 200
    And match response.id == original.id
    And match response.amount == 10000
    And match response.duplicate == true

  Scenario Outline: Check that an invalid <field> is rejected with 422
    Given request txn({ <field>: <value> })
    When method post
    Then status 422
    And match response.detail[0].loc contains '<field>'

    Examples:
      | field       | value              |
      | pan         | '41111'            |
      | pan         | '4111x11111111111' |
      | expiry      | '2813'             |
      | amount      | 0                  |
      | stan        | '12345'            |
      | terminal_id | 'TERM01'           |
      | currency    | 'NGN'              |
      | type        | 'cashback'         |
