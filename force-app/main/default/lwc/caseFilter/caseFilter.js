import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { getRecord } from "lightning/uiRecordApi";
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from "lightning/actions";
import getCaseFilterQueues from '@salesforce/apex/CaseFilterController.getQueues';
import createCaseFilterRecord from '@salesforce/apex/CaseFilterController.createCaseFilterRecord';

import quarantine from '@salesforce/label/c.constQuarantine';
import senderErrorMessage from '@salesforce/label/c.senderErrorMessage';
import blockForQueueErrorMessage from '@salesforce/label/c.BlockForQueueErrorMessage';
import subjectErrorMessage from '@salesforce/label/c.subjectErrorMessage';
import error from '@salesforce/label/c.constError';
import success from '@salesforce/label/c.constSuccess';
import successMessage from '@salesforce/label/c.cfSuccessMessage';
import errorMessage from '@salesforce/label/c.cfErrorMessage';
import validationErrorMessage from '@salesforce/label/c.validationErrorMessage';
import saveMessage from '@salesforce/label/c.saveMessage';

import SUPPLIEDEMAIL_FIELD from "@salesforce/schema/Case.SuppliedEmail";
import OWNER_FIELD from "@salesforce/schema/Case.OwnerId";
import CASESUBJECT_FIELD from "@salesforce/schema/Case.Subject";

const CASEOWNERNAME_FIELD = 'Case.Owner.Name';
const fields = [SUPPLIEDEMAIL_FIELD, OWNER_FIELD, CASESUBJECT_FIELD, CASEOWNERNAME_FIELD];
export default class CaseFilter extends NavigationMixin(LightningElement) {

  @api recordId;
  suppliedEmail;
  senderEmail;
  subject;
  emptyQueueMessage = 'It looks like you don’t have any queues added yet. Please add queues for whom you want to use this functionality. Make sure to add a queue named Quarantine to filter out cases.';
  ownerObj = {};
  selectedOptions = [];
  defaultOptions = [];
  blockForQueue = [];
  showSpinner = true;
  openModal = false;
  emptyQueue = false;
  labels = {
    quarantine,
    senderErrorMessage,
    blockForQueueErrorMessage,
    subjectErrorMessage,
    error,
    success,
    successMessage,
    errorMessage,
    saveMessage,
    validationErrorMessage
  };
  dUserMap = new Map();

  @wire(getRecord, {
    recordId: "$recordId",
    fields
  }) caseRecord({ error, data }) {
    if (data) {
      this.getBlockQueueValues(data);
    }
    if (error) {
      console.log('Error ', error);
    }
  }

  getBlockQueueValues(data) {
    getCaseFilterQueues()
      .then(result => {
        const queues = [];
        if (result) {
          for (const key in result) {
            if (key !== this.labels.quarantine) {
              queues.push({
                label: key,
                value: result[key]
              });
            }
          }
        }
        this.blockForQueue = queues;
        this.emptyQueue = (this.blockForQueue.length === 0);
        this.addDefaultValues(data);
        this.openModal = true;
      })
      .catch(error => {
        console.log('Error: ', error)
      });
  }

  addDefaultValues(caseInfo) {
    if (caseInfo) {
      this.suppliedEmail = caseInfo.fields.SuppliedEmail.value;
      this.subject = caseInfo.fields.Subject.value;

      this.ownerObj = {
        label: caseInfo.fields.Owner.value.fields.Name.value,
        value: caseInfo.fields.OwnerId.value
      }
      this.blockForQueue.push(...[this.ownerObj]);
      this.defaultOptions.push(...[this.ownerObj.value]);
      this.dUserMap.set(this.ownerObj.value, this.ownerObj.label);
    }
  }

  handleEmailChange(event) {
    const { value } = event.target;
    this.senderEmail = value;
  }

  handleSubjectChange(event) {
    this.subject = event.target.value;
    this.validateSubject(event.target);
  }

  validateSubject(subjectInput) {
    if (this.subject.length < 3) {
      subjectInput.setCustomValidity(this.labels.validationErrorMessage);
    } else {
      subjectInput.setCustomValidity('');
    }
    subjectInput.reportValidity();
  }

  handleQueueChange(event) {
    this.showSpinner = true;
    const value = event.detail.value;
    const updatedValues = value.map(value => {
      return this.dUserMap.has(value) ? this.dUserMap.get(value) : value;
    });
    this.selectedOptions = updatedValues.join('; ');
    this.showSpinner = false;
  }

  handleSave() {
    const record = this.assignDefaultsToRecord(this.senderEmail, this.subject, this.selectedOptions);
    const errorMessage = this.validateRecord(record);

    if (errorMessage) {
      this.showToast(this.labels.error, errorMessage, this.labels.error);
    } else {
      this.createCFRecord(this.recordId, JSON.stringify(record));
    }
  }

  assignDefaultsToRecord(senderEmail, subject, selectedOptions) {
    senderEmail = (senderEmail == undefined) ? this.suppliedEmail : senderEmail;
    if (selectedOptions.length == 0) {
      selectedOptions = (this.defaultOptions.length > 0) ? this.defaultOptions.join('; ') : selectedOptions;
    }

    const record = {
      From_Sender__c: senderEmail,
      Subject__c: subject,
      Block_For_Queues__c: selectedOptions
    };
    return record;
  }

  createCFRecord(caseId, record) {
    createCaseFilterRecord({ caseId: caseId, record: record })
      .then(() => {
        this.showToast(this.labels.saveMessage, this.labels.successMessage, this.labels.success);
        this.redirectToCaseListView();
      })
      .catch(error => {
        console.log('Error: ', error);
        this.showToast(this.labels.error, this.labels.errorMessage, this.labels.error);
      })
      .finally(() => {
        this.showSpinner = false;
        this.openModal = false;
        this.dispatchEvent(new CloseActionScreenEvent());
      })
  }

  handleCancel() {
    this.openModal = false;
    this.dispatchEvent(new CloseActionScreenEvent());
  }

  isValidEmail(email) {
    const emailRegex = /^([\w-]+(?:\.[\w-]+)*)@((?:[\w-]+\.)*\w[\w-]{0,66})\.([a-z]{2,6}(?:\.[a-z]{2})?)$/;
    return emailRegex.test(email);
  }

  hasMultipleEmails(emailAddresses) {
    return emailAddresses.length > 1;
  }

  validateRecord(record) {
    const { From_Sender__c, Subject__c, Block_For_Queues__c } = record;
    let errorMessage = '';

    if (!From_Sender__c || From_Sender__c.trim() === '' || !(this.isValidEmail(From_Sender__c))) {
      errorMessage += this.labels.senderErrorMessage;
    }

    if (Subject__c && (Subject__c.trim() !== '' && Subject__c.length < 3)) {
      errorMessage += this.labels.subjectErrorMessage;
    }
    if (Block_For_Queues__c.length == 0) {
      errorMessage += this.labels.blockForQueueErrorMessage;
    }

    return errorMessage;
  }

  showToast(title, message, variant) {
    const event = new ShowToastEvent({
      title: title,
      message: message,
      variant: variant,
      mode: 'dismissable'
    });
    this.dispatchEvent(event);
  }

  redirectToCaseListView() {
    this[NavigationMixin.Navigate]({
      type: 'standard__objectPage',
      attributes: {
        objectApiName: 'Case',
        actionName: 'list'
      },
      state: {
        filterName: 'Quarantine_Case'
      }
    });
  }

}