$(document).ready(() => $(".fancybox").fancybox({
  type: "iframe",
  maxWidth: 800,
  maxHeight: 600,
  width: "70%",
  height: "70%",
  autoSize: false,
  closeClick: false,
  openEffect: "none",
  closeEffect: "none",
  // "Test this URL" opens the address which is in the box at the time of the click.
  // Fancybox has already read the link's href by now, so it has to be replaced here.
  beforeLoad() {
    if (!$(this.element).hasClass("js--dynamicFancybox")) return true;

    this.href = $(".js--fancyboxUrl").val().trim();
    return this.href !== ""; // false opens nothing
  }
}));
