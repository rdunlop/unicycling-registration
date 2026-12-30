class ChosenEnabler {
  constructor(selects) {
    this.selects = selects;
    this.selects.select2({
      placeholder: "Select an Option"});
  }
};
