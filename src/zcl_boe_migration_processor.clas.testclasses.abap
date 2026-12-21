*"* use this source file for your ABAP unit test classes

"! <p class="shorttext" lang="EN">An adapter that behaves as it was told</p>
CLASS ltd_posting DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    TYPES requests TYPE STANDARD TABLE OF zif_boe_posting=>request WITH EMPTY KEY.

    INTERFACES zif_boe_posting.

    CONSTANTS accounting_document TYPE zboe_document VALUE '1400000001'.

    "! What the check returns.
    DATA findings TYPE zif_boe_posting=>messages.
    "! Cheque number the posting of which raises.
    DATA rejected_number TYPE zboe_number.
    "! abap_true: a document exists for every id that is asked for.
    DATA has_document TYPE abap_bool.
    "! abap_true: nobody can tell whether a document exists.
    DATA is_unreachable TYPE abap_bool.
    "! What was asked to be posted, in this order.
    DATA posted TYPE requests.

  PRIVATE SECTION.
    CONSTANTS any_document TYPE zif_boe_posting=>document VALUE IS INITIAL.
ENDCLASS.


CLASS ltd_posting IMPLEMENTATION.

  METHOD zif_boe_posting~check.
    result = findings.
  ENDMETHOD.

  METHOD zif_boe_posting~post.
    INSERT request INTO TABLE posted.

    IF request-bill-boe_number = rejected_number.
      RAISE EXCEPTION NEW zcx_boe_posting( messages = VALUE #( ( id = 'F5' number = '201' severity = 'E' ) ) ).
    ENDIF.

    result = VALUE #( company_code        = request-bill-company_code
                      accounting_document = accounting_document ).
  ENDMETHOD.

  METHOD zif_boe_posting~reverse.
    result = any_document.
  ENDMETHOD.

  METHOD zif_boe_posting~find_document.
    IF is_unreachable = abap_true.
      RAISE EXCEPTION NEW zcx_boe_posting( messages = VALUE #( ( id = 'F5' number = '999' severity = 'E' ) ) ).
    ENDIF.

    IF has_document = abap_true.
      result-accounting_document = accounting_document.
    ENDIF.
  ENDMETHOD.

ENDCLASS.


"! <p class="shorttext" lang="EN">Hands out the adapter it was given</p>
CLASS ltd_provider DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_boe_posting_provider.

    CONSTANTS missing_class TYPE zboe_class_name VALUE 'ZCL_GONE'.
    CONSTANTS missing_class_message TYPE symsgno VALUE '010'.

    "! Adapter of the system; unbound, the registered class is unusable.
    DATA adapter TYPE REF TO zif_boe_posting.
ENDCLASS.


CLASS ltd_provider IMPLEMENTATION.

  METHOD zif_boe_posting_provider~posting.
    IF adapter IS NOT BOUND.
      RAISE EXCEPTION TYPE zcx_boe_adapter
        MESSAGE ID 'ZBOE' TYPE 'E' NUMBER missing_class_message WITH missing_class.
    ENDIF.

    result = adapter.
  ENDMETHOD.

  METHOD zif_boe_posting_provider~register ##NEEDED.
  ENDMETHOD.

ENDCLASS.


"! <p class="shorttext" lang="EN">Writes down what it is told</p>
CLASS ltd_listener DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_boe_migration_listener.

    "! Calls in the order they came: the word before, or the status of the outcome.
    DATA calls TYPE string_table.
    "! abap_true: the note before a posting cannot be stored.
    DATA is_broken TYPE abap_bool.
ENDCLASS.


CLASS ltd_listener IMPLEMENTATION.

  METHOD zif_boe_migration_listener~before_posting.
    IF is_broken = abap_true.
      RAISE EXCEPTION NEW zcx_boe_migration( ).
    ENDIF.

    INSERT `before` INTO TABLE calls.
  ENDMETHOD.

  METHOD zif_boe_migration_listener~after_cheque.
    INSERT CONV #( outcome-status ) INTO TABLE calls.
  ENDMETHOD.

ENDCLASS.


CLASS ltc_migration_processor DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    CONSTANTS first_id TYPE sysuuid_x16 VALUE '00000000000000000000000000000001'.
    CONSTANTS second_id TYPE sysuuid_x16 VALUE '00000000000000000000000000000002'.

    DATA posting TYPE REF TO ltd_posting.
    DATA provider TYPE REF TO ltd_provider.
    DATA listener TYPE REF TO ltd_listener.
    "! Two cheques, A and B, that were never tried before.
    DATA batch TYPE zif_boe_migration_processor=>batch.
    DATA cut TYPE REF TO zif_boe_migration_processor.

    METHODS setup.

    METHODS given_cheque_then_document     FOR TESTING RAISING cx_static_check.
    METHODS given_cheque_then_mig_request  FOR TESTING RAISING cx_static_check.
    METHODS given_finding_then_not_posted  FOR TESTING RAISING cx_static_check.
    METHODS given_warning_then_posted      FOR TESTING RAISING cx_static_check.
    METHODS given_rejection_then_failed    FOR TESTING RAISING cx_static_check.
    METHODS given_rejection_then_next_ok   FOR TESTING RAISING cx_static_check.
    METHODS given_late_document_then_found FOR TESTING RAISING cx_static_check.
    METHODS given_doubt_then_in_process    FOR TESTING RAISING cx_static_check.
    METHODS given_retry_and_doc_then_found FOR TESTING RAISING cx_static_check.
    METHODS given_retry_no_doc_then_posted FOR TESTING RAISING cx_static_check.
    METHODS given_retry_doubt_then_no_post FOR TESTING RAISING cx_static_check.
    METHODS given_register_only_then_no_do FOR TESTING RAISING cx_static_check.
    METHODS given_no_adapter_then_reason   FOR TESTING RAISING cx_static_check.
    METHODS when_processed_then_told       FOR TESTING RAISING cx_static_check.
    METHODS given_no_note_then_not_posted  FOR TESTING RAISING cx_static_check.

ENDCLASS.


CLASS ltc_migration_processor IMPLEMENTATION.

  METHOD setup.
    posting           = NEW #( ).
    provider          = NEW #( ).
    provider->adapter = posting.
    listener          = NEW #( ).

    batch = VALUE #( company_code = 'GR01'
                     posting_date = '20261231'
                     cheques      = VALUE #( ( posting_id = first_id
                                               item       = VALUE #( boe_number    = 'A'
                                                                     customer      = '0000100001'
                                                                     due_date      = '20270331'
                                                                     target_status = '10' ) )
                                             ( posting_id = second_id
                                               item       = VALUE #( boe_number    = 'B'
                                                                     target_status = '10' ) ) ) ).

    cut = NEW zcl_boe_migration_processor( provider ).
  ENDMETHOD.

  METHOD given_cheque_then_document.
    " ACT - without a listener, the way a program calls it
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = lines( outcomes )
                                        exp = 2
                                        msg = `Every cheque of the batch has an outcome` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-posting_id
                                        exp = first_id
                                        msg = `The caller recognizes its cheque by the id it gave` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-migrated
                                        msg = `A cheque with a document is migrated` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-document-accounting_document
                                        exp = ltd_posting=>accounting_document
                                        msg = `The outcome names the document` ).
  ENDMETHOD.

  METHOD given_cheque_then_mig_request.
    " ACT
    cut->process( batch ).

    " ASSERT
    DATA(request) = posting->posted[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = request-posting_id
                                        exp = first_id
                                        msg = `The id of the cheque is the id of the posting` ).
    cl_abap_unit_assert=>assert_true( act = request-is_migration
                                      msg = `The offsetting entry must go to the migration account` ).
    cl_abap_unit_assert=>assert_equals( act = request-posting_date
                                        exp = batch-posting_date
                                        msg = `Every document gets the posting date of the batch` ).
    cl_abap_unit_assert=>assert_equals( act = request-new_status
                                        exp = '10'
                                        msg = `The bill enters accounting in the status of the file` ).
    cl_abap_unit_assert=>assert_equals( act = request-bill
                                        exp = VALUE zif_boe_posting=>bill( direction    = 'R'
                                                                           company_code = 'GR01'
                                                                           boe_number   = 'A'
                                                                           customer     = '0000100001'
                                                                           due_date     = '20270331' )
                                        msg = `The bill carries the values of the cheque` ).
  ENDMETHOD.

  METHOD given_finding_then_not_posted.
    " ARRANGE
    posting->findings = VALUE #( ( id = 'ZBOE' number = '020' severity = 'E' ) ).

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_initial( act = posting->posted
                                         msg = `A cheque the check stops must not be posted` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-failed
                                        msg = `A cheque the check stops has failed` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-messages
                                        exp = posting->findings
                                        msg = `The user sees what the check found` ).
  ENDMETHOD.

  METHOD given_warning_then_posted.
    " ARRANGE
    posting->findings = VALUE #( ( id = 'ZBOE' number = '069' severity = 'W' ) ).

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-migrated
                                        msg = `A warning does not stop a cheque` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-messages
                                        exp = posting->findings
                                        msg = `The warning is kept with the outcome` ).
  ENDMETHOD.

  METHOD given_rejection_then_failed.
    " ARRANGE
    posting->rejected_number = 'A'.

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-failed
                                        msg = `A cheque without a document has failed` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-messages[ 1 ]-number
                                        exp = '201'
                                        msg = `The user sees what accounting said` ).
  ENDMETHOD.

  METHOD given_rejection_then_next_ok.
    " ARRANGE
    posting->rejected_number = 'A'.

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 2 ]-status
                                        exp = zif_boe_migration=>item_status-migrated
                                        msg = `A cheque that fails does not hold up the next one` ).
  ENDMETHOD.

  METHOD given_late_document_then_found.
    " ARRANGE - accounting posts and then reports a failure
    posting->rejected_number = 'A'.
    posting->has_document    = abap_true.

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-migrated
                                        msg = `The document decides, not the exception` ).
    cl_abap_unit_assert=>assert_not_initial( act = outcomes[ 1 ]-document
                                             msg = `The outcome names the document that was found` ).
  ENDMETHOD.

  METHOD given_doubt_then_in_process.
    " ARRANGE
    posting->rejected_number = 'A'.
    posting->is_unreachable  = abap_true.

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-in_process
                                        msg = `Failed would invite a second posting of a document that may exist` ).
    cl_abap_unit_assert=>assert_equals( act = lines( outcomes[ 1 ]-messages )
                                        exp = 2
                                        msg = `Both the rejection and the failed search are reported` ).
  ENDMETHOD.

  METHOD given_retry_and_doc_then_found.
    " ARRANGE
    batch-cheques[ 1 ]-is_retry = abap_true.
    posting->has_document = abap_true.

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = lines( posting->posted )
                                        exp = 1
                                        msg = `Only the cheque that was not tried before is posted` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-document-accounting_document
                                        exp = ltd_posting=>accounting_document
                                        msg = `The cheque gets the document of the earlier attempt` ).
  ENDMETHOD.

  METHOD given_retry_no_doc_then_posted.
    " ARRANGE
    batch-cheques[ 1 ]-is_retry = abap_true.

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = lines( posting->posted )
                                        exp = 2
                                        msg = `A cheque without a document is posted again` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-migrated
                                        msg = `The second attempt counts` ).
  ENDMETHOD.

  METHOD given_retry_doubt_then_no_post.
    " ARRANGE
    batch-cheques[ 1 ]-is_retry = abap_true.
    posting->is_unreachable = abap_true.

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = lines( posting->posted )
                                        exp = 1
                                        msg = `Without an answer about the earlier document nothing is posted` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-in_process
                                        msg = `The outcome stays open` ).
  ENDMETHOD.

  METHOD given_register_only_then_no_do.
    " ARRANGE - not even a usable adapter is needed
    provider->adapter = VALUE #( ).
    batch-cheques[ 1 ]-item-is_register_only = abap_true.

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 1 ]-status
                                        exp = zif_boe_migration=>item_status-migrated
                                        msg = `A cheque for the register only needs no accounting` ).
    cl_abap_unit_assert=>assert_initial( act = outcomes[ 1 ]-document
                                         msg = `A cheque for the register only has no document` ).
  ENDMETHOD.

  METHOD given_no_adapter_then_reason.
    " ARRANGE
    provider->adapter = VALUE #( ).

    " ACT
    DATA(outcomes) = cut->process( batch ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 2 ]-status
                                        exp = zif_boe_migration=>item_status-failed
                                        msg = `Without a usable adapter no cheque can be posted` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 2 ]-messages[ 1 ]-number
                                        exp = ltd_provider=>missing_class_message
                                        msg = `Every cheque says what is wrong with the adapter` ).
    cl_abap_unit_assert=>assert_equals( act = outcomes[ 2 ]-messages[ 1 ]-variable_1
                                        exp = ltd_provider=>missing_class
                                        msg = `The message names the registered class` ).
  ENDMETHOD.

  METHOD when_processed_then_told.
    " ACT
    cut->process( batch    = batch
                  listener = listener ).

    " ASSERT
    cl_abap_unit_assert=>assert_equals(
      act = listener->calls
      exp = VALUE string_table( ( `before` ) ( `40` ) ( `before` ) ( `40` ) )
      msg = `The outcome of a cheque is handed over before the next one is posted` ).
  ENDMETHOD.

  METHOD given_no_note_then_not_posted.
    " ARRANGE
    listener->is_broken = abap_true.

    " ACT
    TRY.
        cut->process( batch    = batch
                      listener = listener ).
        cl_abap_unit_assert=>fail( msg = `A listener that cannot go on must stop the batch` ).
      CATCH zcx_boe_migration.
        " ASSERT
        cl_abap_unit_assert=>assert_initial( act = posting->posted
                                             msg = `Without the note a crash would leave no trace: do not post` ).
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
