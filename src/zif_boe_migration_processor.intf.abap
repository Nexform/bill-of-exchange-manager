"! <p class="shorttext synchronized" lang="EN">Posts the cheques of a migration one by one</p>
"! Takes cheques, posts each of them through the posting adapter of the system
"! and tells what became of each. It knows neither the migration run nor the
"! application: the background job calls it for the cheques of a run, and any
"! other program can call it for cheques of its own.
"! <br>
"! The cheques are taken as they are. A program that does not take them from a
"! checked run checks them first, for example with {@link zif_boe_item_validator}.
"! <br>
"! Transaction handling: every document is committed on its own, so a cheque
"! that fails does not take back the others. The caller therefore must have no
"! uncommitted changes, and it must be allowed to commit - never call this from
"! a RAP behavior pool.
INTERFACE zif_boe_migration_processor
  PUBLIC.

  TYPES:
    "! A cheque that is to be posted.
    BEGIN OF cheque,
      "! Identifies the cheque for good: under the same id it is never posted
      "! twice. The caller keeps the id and passes it again when it repeats
      "! the cheque.
      posting_id TYPE sysuuid_x16,
      "! The cheque was tried before and its outcome may be unknown: the
      "! processor looks for its document before it posts.
      is_retry   TYPE abap_bool,
      item       TYPE zif_boe_migration=>item,
    END OF cheque.
  TYPES cheques TYPE STANDARD TABLE OF cheque WITH EMPTY KEY.

  TYPES:
    "! Cheques that are posted in one company code with one posting date.
    BEGIN OF batch,
      company_code TYPE zboe_company_code,
      posting_date TYPE zboe_posting_date,
      cheques      TYPE cheques,
    END OF batch.

  TYPES:
    "! What became of one cheque.
    BEGIN OF outcome,
      posting_id TYPE sysuuid_x16,
      "! Migrated, failed or - when nobody can tell whether the document
      "! exists - in process, see {@link zif_boe_migration.DATA:item_status}.
      status     TYPE zboe_item_status,
      "! Initial when the cheque failed or needs no document.
      document   TYPE zif_boe_posting=>document,
      "! What the adapter or accounting said about the cheque.
      messages   TYPE zif_boe_posting=>messages,
    END OF outcome.
  TYPES outcomes TYPE STANDARD TABLE OF outcome WITH EMPTY KEY.

  "! Posts the cheques of a batch in the order they are given.
  "! A cheque that is kept in the register only gets no document and counts as
  "! migrated. A system without a usable posting adapter fails every other cheque.
  "!
  "! @parameter batch             | The cheques with their company code and posting date
  "! @parameter listener          | Is told about every cheque while the batch is running, to
  "!                                store the outcome at once; not needed by a caller that waits
  "!                                for the result
  "! @parameter result            | One outcome per cheque, in the order of the batch
  "! @raising   zcx_boe_migration | The listener could not go on; the cheques after that point
  "!                                were not touched
  METHODS process
    IMPORTING batch         TYPE batch
              listener      TYPE REF TO zif_boe_migration_listener OPTIONAL
    RETURNING VALUE(result) TYPE outcomes
    RAISING   zcx_boe_migration.

ENDINTERFACE.
